--[[
    MANGO RUSH - logique d'une course
    Aucun objet Roblox ici : ce module calcule la piste, la physique, les
    collisions et les bonus. L'affichage lit ensuite son etat.
    Repere : x = gauche/droite, y = hauteur des pieds, z = distance parcourue.
]]
local Sim = {}
Sim.__index = Sim

local STEP = 1 / 120
local STEP_UP = 2 -- hauteur qu'on peut monter sans se cogner
local BARRIER_STEP = 1.9 -- pareil pour une barriere : si on arrive presque au-dessus, on se pose dessus
local HIGH_STEP = 2.5 -- un peu plus pour la grande : elle reste facile a sauter
local LATE_JUMP = 0.08 -- un saut appuye juste trop tard compte quand meme
local TRIP = 24 -- petit saut quand on trebuche sur une barriere
local PLAYER_HALF = 1.05
local STAND_HEIGHT = 4.2
local ROLL_HEIGHT = 2
local COIN_RADIUS = 1.15
local LOW_COIN, HIGH_COIN = 1.6, 4.7 -- hauteur des pieces a sauter / sous lesquelles glisser
local TRAIN_APPROACH = 0.5 -- un train mobile avance de 0.5 stud par stud couru
local TRAIN_WAKE = 200 -- il demarre quand le joueur est a cette distance
local BUMP_GRACE = 0.7 -- secondes ou un meme choc ne compte pas deux fois
local HALF_WIDTH = { train = 4, ramp = 4, low = 3.5, high = 3.5 }

-- opts : rng() -> [0,1[
function Sim.new(config, opts)
    local self = setmetatable({}, Sim)
    self.cfg = config
    self.rng = opts.rng
    self.durations = opts.durations

    -- time est le minuteur : il s'arrete des que dead est vrai
    self.time, self.z = 0, 0
    self.lastX, self.lastY, self.lastZ = 0, 0, 0
    self.viewX, self.viewY, self.viewZ = 0, 0, 0
    self.clean, self.stopped = 0, false -- minuteur : temps sans toucher une piece
    self.cruise, self.speed = config.START_SPEED, config.START_SPEED -- vitesse normale, vitesse reelle
    self.lane, self.x, self.y, self.vy = 0, 0, 0, 0
    self.grounded, self.sinceGround, self.jumpBuffer = true, 0, 0
    self.roll = 0
    self.dead = false
    self.bumped = nil -- moment du dernier choc : un autre avant DANGER_TIME fait perdre
    self.bumps = 0 -- nombre de chocs de la partie
    self.warned = nil -- moment ou l'ecran devient rouge : la prochaine faute fait perdre
    self.bounces = 0 -- rebonds deja faits sur la lave
    self.rebound = false -- en train de remonter : on traverse les trains pour se poser dessus
    self.passing = nil -- barriere que l'on est en train de traverser
    self.late = nil -- barriere touchee a l'instant : { obj, time }, un saut tout de suite la pardonne

    self.obstacles, self.pickups, self.events = {}, {}, {}
    self.nextId = 0
    self.accumulator = 0

    -- Generation : "path" est un couloir toujours franchissable
    self.path = 0
    self.pathLog = {} -- { z, lane, kind } (sert aux tests)
    self.busy = { [-1] = 0, [0] = 0, [1] = 0 }
    self.rowZ, self.nextRow = 0, 150
    if config.LAVA then -- on part sur un toit
        self.y = config.TRAIN_HEIGHT
        self.lastY, self.viewY = self.y, self.y
        self:addPlatform(0, -30, 4)
        self.nextRow = self.busy[0]
    end
    self:generate()
    return self
end

function Sim:emit(kind, obj)
    table.insert(self.events, { kind = kind, obj = obj })
end

function Sim:drainEvents()
    local events = self.events
    self.events = {}
    return events
end

-- ===== Generation de la piste =====

function Sim:addObstacle(kind, lane, z, len, bottom, top, extra)
    self.nextId += 1
    local o = { id = self.nextId, kind = kind, lane = lane, z = z, len = len, bottom = bottom, top = top }
    for k, v in extra or {} do
        o[k] = v
    end
    table.insert(self.obstacles, o)
    self:emit("spawn", o)
    return o
end

function Sim:addPickup(kind, lane, z, y)
    self.nextId += 1
    local p = { id = self.nextId, kind = kind, lane = lane, z = z, y = y }
    table.insert(self.pickups, p)
    self:emit("spawn", p)
end

-- base : hauteur du sol sous la barriere (0, ou le toit d'un train)
function Sim:addBarrier(lane, z, base, kind)
    local c = self.cfg
    base = base or 0
    if (kind or if self.rng() < 0.55 then "low" else "high") == "low" then
        return self:addObstacle("low", lane, z, c.BARRIER_LENGTH, base, base + c.LOW_TOP, { base = base })
    end
    return self:addObstacle("high", lane, z, c.BARRIER_LENGTH, base + c.HIGH_BOTTOM, base + c.HIGH_TOP, { base = base })
end

-- Part des obstacles difficiles : elle monte avec la distance
function Sim:hardness(z)
    return if z < 300 then 0 else math.min(0.7, self.cfg.HARD + z / 9000)
end

-- Barriere sur toute la largeur : tous les couloirs libres ont la meme, changer de couloir ne sert a rien
function Sim:addBarrierWall(path, z, kind)
    local first = self:addBarrier(path, z, 0, kind)
    for lane = -1, 1 do
        if lane ~= path and self.busy[lane] + self.cruise * 0.55 <= z then
            self:addObstacle(first.kind, lane, z, first.len, first.bottom, first.top, { base = 0 })
        end
    end
    return first.kind
end

-- Pieces en travers du chemin : il faut sauter ou glisser, comme une barriere.
-- Renvoie le geste a faire et l'endroit ou ca commence.
function Sim:addCoinHurdle(lane, z)
    local around = if self.cfg.DENSE then { -4, 0, 4 } else { 0 } -- mode dense : trois rangees au lieu d'une
    local low = self.rng() < 0.5
    for _, k in around do
        self:addPickup("coin", lane, z + k, if low then LOW_COIN else HIGH_COIN)
        if not low then
            self:addPickup("coin", lane, z + k, HIGH_COIN + 2.6)
        end
    end
    return if low then "low" else "high", z + around[1]
end

-- Sur un toit : une barriere (barrier : la chance d'en avoir une), ou une rangee de pieces, basse (a sauter) ou
-- haute (a passer en glissade). Renvoie le geste a faire et l'endroit ou ca commence.
function Sim:addRoofHurdle(lane, z, barrier)
    local roof = self.cfg.TRAIN_HEIGHT
    if barrier and self.rng() < barrier then
        return self:addBarrier(lane, z, roof).kind, z
    end
    if self.rng() < 0.6 then
        for k = -1, 1 do
            self:addPickup("coin", lane, z + k * 3.5, roof + LOW_COIN)
        end
        return "low", z - 3.5
    end
    for k = -1, 1, 2 do
        self:addPickup("coin", lane, z + k * 2, roof + HIGH_COIN)
        self:addPickup("coin", lane, z + k * 2, roof + HIGH_COIN + 2.6)
    end
    return "high", z
end

-- Barrieres et rangees de pieces sur le toit d'un train, avec le temps de retomber
-- entre deux. Jamais de barriere collee au debut : on doit la voir venir.
function Sim:addRoofCoins(lane, z, len)
    local d = math.min(math.max(20, self.cruise * 0.4), len / 2)
    while d <= len - 12 do
        self:addRoofHurdle(lane, z + d, if d >= self.cruise * 0.4 then 0.6 else nil)
        d += math.max(38, self.cruise * 1.05)
    end
end

-- ===== Mode Sol en lave : des trains a la suite, jamais de sol =====

-- Trains colles les uns aux autres
function Sim:addPlatform(lane, z, cars)
    local c = self.cfg
    local color = 1 + math.floor(self.rng() * 4)
    while cars > 0 do
        local n = math.min(3, cars)
        self:addObstacle("train", lane, z, n * c.CAR_LENGTH, 0, c.TRAIN_HEIGHT, { cars = n, color = color })
        z += n * c.CAR_LENGTH
        cars -= n
    end
    self.busy[lane] = z
end

-- Le chemin sur continue : soit un trou a sauter, soit un train a cote qui commence
-- avant la fin de celui-ci. Les distances suivent la vitesse : on a toujours le temps.
function Sim:generateLava()
    local speed, rng, size = self.cruise, self.rng, self.cfg.CAR_LENGTH
    local from = self.path
    local finish = self.busy[from]
    local options = {}
    for _, lane in { from - 1, from + 1 } do
        if lane >= -1 and lane <= 1 and self.busy[lane] <= finish - speed then
            table.insert(options, lane)
        end
    end
    local start, d
    if #options > 0 and rng() < 0.6 then
        self.path = options[1 + math.floor(rng() * #options)]
        start, d = finish - speed * 0.9, finish + speed * 0.5
        table.insert(self.pathLog, { z = start + speed * 0.15, lane = from, kind = "none" })
        if rng() < 0.8 then -- des pieces au bout du train qu'il faut quitter
            for k = finish - speed * 0.3, finish - 3, 5 do
                self:addPickup("coin", from, k, self.cfg.TRAIN_HEIGHT + 2.5)
            end
        end
    else
        start = finish + speed * (0.2 + rng() * 0.14)
        d = start + speed * 0.9
        table.insert(self.pathLog, { z = finish, lane = from, kind = "low" }) -- sauter le trou
    end
    local path = self.path
    self:addPlatform(path, start, math.ceil(speed * (1.7 + rng() * 1.7) / size))
    finish = self.busy[path]
    -- des pieces sur le toit, mais jamais pres du bord
    while d <= finish - speed * 1.05 do
        local kind, from = self:addRoofHurdle(path, d, 0.35 + self:hardness(d) * 0.6)
        table.insert(self.pathLog, { z = from, lane = path, kind = kind })
        d += math.max(36, speed * (0.95 - self:hardness(d) * 0.15))
    end
    -- les autres trains : souvent couverts de pieces, et ils s'arretent plus tot
    for lane = -1, 1 do
        if lane ~= path and rng() < 0.9 then
            local z = math.max(self.busy[lane] + speed * 0.5, start + rng() * speed * 0.5)
            local room = math.min(3, math.floor((finish - speed * 1.2 - z) / size))
            if room >= 1 then
                self:addPlatform(lane, z, 1 + math.floor(rng() * room))
                if rng() < 0.8 then
                    for k = z + 4, self.busy[lane] - 4, 5 do
                        self:addPickup("coin", lane, k, self.cfg.TRAIN_HEIGHT + 2.5)
                    end
                else
                    self:addBarrier(lane, (z + self.busy[lane]) / 2, self.cfg.TRAIN_HEIGHT)
                end
            end
        end
    end
    self.nextRow = finish
end

function Sim:addTrain(lane, z, onlyRamp)
    local c = self.cfg
    local cars = 1 + math.floor(self.rng() * 3)
    local len = cars * c.CAR_LENGTH
    local r = self.rng()
    local color = 1 + math.floor(self.rng() * 4)
    if onlyRamp or r < 0.35 then
        self:addObstacle("ramp", lane, z, c.RAMP_LENGTH, 0, c.TRAIN_HEIGHT)
        z += c.RAMP_LENGTH
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color })
        self:addRoofCoins(lane, z, len)
        self.busy[lane] = z + len
    elseif r < 0.55 + self:hardness(z) * 0.4 and z > 500 then
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color, moving = true })
        -- il arrive de plus loin : ce qu'il traverse doit rester vide
        self.busy[lane] = z + len + TRAIN_WAKE * TRAIN_APPROACH + 10
    else
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color })
        self:addRoofCoins(lane, z, len)
        self.busy[lane] = z + len
    end
end

-- Figures : des obstacles a la suite sur les trois couloirs. Renvoie l'endroit ou la figure finit.
function Sim:generateFigure(path, start, z)
    local rng, dense = self.rng, self.cfg.DENSE
    local gap = math.max(54, self.cruise * 0.95) -- le temps de finir un geste avant le suivant
    local function wall(kind)
        table.insert(self.pathLog, { z = z, lane = path, kind = self:addBarrierWall(path, z, kind) })
    end
    local function hurdle()
        local kind, from = self:addCoinHurdle(path, z)
        table.insert(self.pathLog, { z = from, lane = path, kind = kind })
    end
    local function coin(lane, d, y)
        self:addPickup("coin", lane, d, y)
        if dense then
            self:addPickup("coin", lane, d, y + 2.6)
        end
    end
    local share = self.cfg.WALL or math.min(0.9, 0.45 + z / 12000)
    local function line(from, to) -- des pieces dans les mauvais couloirs
        for lane = -1, 1 do
            if lane ~= path and rng() < share then
                for d = from, to, if dense then 4 else 6 do
                    coin(lane, d, 2.5)
                end
            end
        end
    end
    local pick = rng()
    local alley = pick >= 0.35 and pick < 0.6 and path == 0
    if not alley then
        line(start, z - 9)
    end
    if pick < 0.35 then -- trois rangees : haute, basse, haute (ou l'inverse), des pieces entre deux
        local low = rng() < 0.35
        for i = 1, 3 do
            wall(if (i % 2 == 1) == low then "low" else "high")
            if i < 3 then
                if dense then
                    line(z + gap * 0.4, z + gap * 0.85)
                else
                    for lane = -1, 1 do
                        if lane ~= path and rng() < 0.75 then
                            coin(lane, z + gap / 2, 2.5)
                        end
                    end
                end
                z += gap
            end
        end
    elseif alley then -- allee : des pieces des deux cotes, tout se passe au milieu
        local first = z
        for _, kind in { "low", "high", "low" } do
            self:addBarrier(0, z, 0, kind)
            table.insert(self.pathLog, { z = z, lane = 0, kind = kind })
            z += gap
        end
        hurdle()
        for d = math.min(start, first), z, if dense then 5 else 6 do
            coin(-1, d, 2.5)
            coin(1, d, 2.5)
        end
    elseif pick < 0.8 then -- barrieres basses, puis un bouquet de pieces
        wall("low")
        z += gap
        hurdle()
        for lane = -1, 1 do
            if lane ~= path then
                for k = -1, 1 do
                    self:addPickup("coin", lane, z + k * 3, 3.2 + k * 1.7)
                end
            end
        end
    else -- trois rampes vers trois trains
        local c = self.cfg
        local cars = 2 + math.floor(rng() * 2)
        local len, roof = cars * c.CAR_LENGTH, z + c.RAMP_LENGTH
        table.insert(self.pathLog, { z = z, lane = path, kind = "none" })
        for lane = -1, 1 do
            self:addObstacle("ramp", lane, z, c.RAMP_LENGTH, 0, c.TRAIN_HEIGHT)
            self:addObstacle("train", lane, roof, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = 1 + math.floor(rng() * 4) })
            self.busy[lane] = roof + len
            if lane ~= path then
                self:addRoofCoins(lane, roof, len)
            end
        end
        local d = math.max(24, self.cruise * 0.6)
        if d <= len - self.cruise * 0.4 then
            local kind, from = self:addRoofHurdle(path, roof + d, 0.6)
            table.insert(self.pathLog, { z = from, lane = path, kind = kind })
        end
        z = roof + len
        table.insert(self.pathLog, { z = z, lane = path, kind = "none" }) -- rester sur ce train jusqu'au bout
    end
    return z
end

function Sim:generateRow()
    local prev, z = self.rowZ, self.nextRow
    local rng = self.rng

    -- 1. Le couloir sur : il ne bouge que vers un couloir libre
    local oldPath = self.path
    local options = {}
    for _, lane in { oldPath - 1, oldPath + 1 } do
        if lane >= -1 and lane <= 1 and self.busy[lane] <= prev - 4 then
            table.insert(options, lane)
        end
    end
    if #options > 0 and rng() < 0.5 then
        self.path = options[1 + math.floor(rng() * #options)]
    end
    local path = self.path

    if math.max(self.busy[-1], self.busy[0], self.busy[1]) + self.cruise * 0.55 <= z and rng() < math.min(0.65, self.cfg.FIGURES + z / 12000) then
        self.rowZ = self:generateFigure(path, prev + math.max(33, self.cruise * 0.6), z)
        self.nextRow = self.rowZ + math.max(55, self.cruise * 1.05)
        return
    end

    local kind, from = "none", z
    local hard = rng() < self:hardness(z)
    local double = hard and rng() < 0.5
    local choice = rng()
    if hard then
        kind = self:addBarrierWall(path, z)
    elseif choice < self.cfg.BARRIERS then
        kind = self:addBarrier(path, z).kind
    elseif choice < self.cfg.HURDLES then
        kind, from = self:addCoinHurdle(path, z)
    end
    table.insert(self.pathLog, { z = from, lane = path, kind = kind })

    local busy = table.clone(self.busy) -- avant les trains de cette rangee

    -- 2. Les autres couloirs (le milieu d'abord)
    for _, lane in { 0, -1, 1 } do
        -- il faut le temps de retomber d'un toit avant l'obstacle suivant
        if not hard and lane ~= path and self.busy[lane] + self.cruise * 0.55 <= z then
            local r = rng()
            -- pas de cul-de-sac derriere un train au milieu
            local trapped = lane ~= 0 and path == -lane and self.busy[0] > z
            if r < 0.5 then
                self:addTrain(lane, z, trapped)
            elseif r < 0.7 then
                self:addBarrier(lane, z)
            else
                self:addCoinHurdle(lane, z)
            end
        end
    end

    -- 3. Murs de pieces : ils poussent le joueur vers le couloir sur.
    -- Il garde le debut du troncon pour changer de couloir.
    local wall = self.cfg.WALL or math.min(0.9, 0.45 + z / 12000)
    local dense = self.cfg.DENSE
    local start = prev + math.max(33, self.cruise * (if dense then 0.5 else 0.6))
    for lane = -1, 1 do
        if lane ~= path and rng() < wall then
            -- apres un train, il faut le temps de retomber du toit
            local d = math.max(start, busy[lane] + self.cruise * 0.55)
            while d <= z - 9 do
                self:addPickup("coin", lane, d, 2.5)
                if dense then
                    self:addPickup("coin", lane, d, 5.1) -- trop haut pour sauter par-dessus
                end
                d += if dense then 4 else 6
            end
        end
    end
    if double then -- une deuxieme barriere juste apres : il faut enchainer deux gestes
        z += math.max(44, self.cruise * 0.85)
        table.insert(self.pathLog, { z = z, lane = path, kind = self:addBarrierWall(path, z) })
    end
    self.rowZ = z
    self.nextRow = z + math.max(55, self.cruise * (if dense then 0.95 else 1.05))
end

function Sim:generate()
    while self.nextRow < self.z + self.cfg.VIEW do
        if self.cfg.LAVA then
            self:generateLava()
        else
            self:generateRow()
        end
    end
end

-- ===== Commandes du joueur =====

function Sim:move(dir)
    if not self.dead then
        self.lane = math.clamp(self.lane + dir, -1, 1)
    end
end

function Sim:jump()
    self.jumpBuffer = 0.3
end

function Sim:slide()
    if self.dead then
        return
    end
    self.roll = self.cfg.ROLL_TIME
    self.jumpBuffer = 0
    if not self.grounded then
        self.vy = math.min(self.vy, -90)
    end
    self:emit("roll")
end

-- ===== Physique =====

function Sim:removePickup(index)
    local p = table.remove(self.pickups, index)
    self:emit("remove", p)
end

-- Avant d'un obstacle, pour une position donnee du joueur
function Sim:nearOf(o, playerZ)
    if o.moving then
        return o.z + math.min(o.z - (playerZ or self.z), TRAIN_WAKE) * TRAIN_APPROACH
    end
    return o.z
end

local function surfaceOf(o, near, z)
    if o.kind == "ramp" then
        return o.top * math.clamp((z - near) / o.len, 0, 1)
    end
    return o.top
end

-- On se pose aussi sur les barrieres, des qu'on arrive presque au-dessus
local function stepOf(o)
    return if o.kind == "low" then BARRIER_STEP elseif o.kind == "high" then HIGH_STEP else STEP_UP
end

function Sim:touches(o, near)
    return self.z >= near
        and self.z <= near + o.len
        and math.abs(self.x - o.lane * self.cfg.LANE_WIDTH) < HALF_WIDTH[o.kind] + PLAYER_HALF
end

function Sim:floor()
    local best = 0
    for _, o in self.obstacles do
        local near = self:nearOf(o)
        if self:touches(o, near) then
            local top = surfaceOf(o, near, self.z)
            if self.y >= top - stepOf(o) then
                best = math.max(best, top)
            end
        end
    end
    return best
end

function Sim:removeObstacle(index)
    local o = table.remove(self.obstacles, index)
    self:emit("remove", o)
end

function Sim:die(reason)
    self.dead = true
    self.deathReason = reason
    self:emit("crash")
end

-- Bords rouges de l'ecran, de 0 a 1 : un flash, puis rouge jusqu'a ce que le choc soit oublie
function Sim:danger()
    if not self.warned then
        return 0
    end
    local strong = 0.34 + 0.66 * math.max(0, 1 - (self.time - self.warned) / 0.9)
    if self.bumped and self.bounces < self.cfg.LAVA_BOUNCES then -- il s'efface en douceur a la fin
        strong *= math.clamp((self.cfg.DANGER_TIME - (self.time - self.bumped)) / 0.5, 0, 1)
    end
    return strong
end

-- Un choc : on continue, mais un autre dans les 4 secondes fait perdre
function Sim:bump()
    if not self.bumped then
        self.bumped, self.warned = self.time, self.time
        self.bumps += 1
        self:emit("bump")
        return true
    end
    return self.time - self.bumped < BUMP_GRACE
end

-- Train en pleine face : perdu. Train de cote ou barriere ratee : un choc (le deuxieme fait perdre)
function Sim:hit(o, lateral)
    local train = o.kind == "train" or o.kind == "ramp"
    if train and (not lateral or not self:bump()) then
        self:die("crash")
    elseif lateral then
        -- cogne sur le cote : renvoye dans le couloir d'ou il vient
        local center = o.lane * self.cfg.LANE_WIDTH
        local side = if self.x < center then -1 else 1
        self.x = center + side * (HALF_WIDTH[o.kind] + PLAYER_HALF + 0.05)
        self.lane = math.clamp(o.lane + side, -1, 1)
        self:emit("stumble")
    else
        self.passing = o
        self.late = self.late or { obj = o, time = self.time }
    end
end

-- Pas de saut a temps : un choc, il trebuche par-dessus la barriere et continue
function Sim:missBarrier()
    local o = self.late.obj
    self.late = nil
    if not self:bump() then
        self:die("crash")
    elseif o.kind == "low" and self.grounded then
        self.vy, self.grounded, self.sinceGround = TRIP, false, 1
    end
end

function Sim:checkObstacles(prevZ)
    local height = if self.roll > 0 then ROLL_HEIGHT else STAND_HEIGHT
    for _, o in self.obstacles do
        local near = self:nearOf(o)
        if self.rebound and o.kind == "train" then
            continue
        elseif o == self.passing then
            if not self:touches(o, near) then
                self.passing = nil
            end
        elseif self:touches(o, near) then
            local blocked
            if o.kind == "train" or o.kind == "ramp" then
                blocked = self.y < surfaceOf(o, near, self.z) - STEP_UP
            else
                blocked = self.y < o.top - stepOf(o) and self.y + height > o.bottom
                if blocked and not self.grounded then -- en l'air, on passe au-dessus de toutes les barrieres
                    self.passing, blocked = o, false
                end
            end
            if blocked then
                self:hit(o, prevZ >= self:nearOf(o, prevZ))
                return -- la liste a pu changer
            end
        end
    end
end

-- Toucher une piece arrete le minuteur ; la course continue
function Sim:touchCoin(p)
    self:emit("coin", p)
    if not self.stopped then
        self.stopped = true -- le minuteur s'arrete, la course continue
        self:emit("timerStop")
    end
end

function Sim:checkPickups(prevZ)
    local height = if self.roll > 0 then ROLL_HEIGHT else STAND_HEIGHT
    local touched
    for i = #self.pickups, 1, -1 do
        local p = self.pickups[i]
        local side = math.abs(p.lane * self.cfg.LANE_WIDTH - self.x)
        if p.z < self.z - 15 then
            self:removePickup(i)
        elseif
            p.z >= prevZ - COIN_RADIUS
            and p.z <= self.z + COIN_RADIUS
            and side < PLAYER_HALF + COIN_RADIUS
            and self.y < p.y + COIN_RADIUS
            and self.y + height > p.y - COIN_RADIUS
        then
            self:removePickup(i)
            touched = p
        end
    end
    if touched then
        self:touchCoin(touched) -- apres la boucle : la liste peut changer
    end
end

function Sim:tick(dt)
    local c = self.cfg
    self.time += dt
    if not self.stopped then
        self.clean += dt
    end
    if self.bumped and self.time - self.bumped >= c.DANGER_TIME then -- le choc est oublie
        self.bumped = nil
        if self.bounces < c.LAVA_BOUNCES then
            self.warned = nil
        end
    end
    self.cruise = math.min(c.MAX_SPEED, c.START_SPEED + self.time * c.ACCEL)
    self.speed = self.cruise
    local prevZ = self.z
    self.z += self.speed * dt

    local target = self.lane * c.LANE_WIDTH
    local maxMove = c.LANE_CHANGE_SPEED * (0.7 + 0.5 * self.speed / c.MAX_SPEED) * dt
    self.x += math.clamp(target - self.x, -maxMove, maxMove)

    -- minuteurs
    self.roll = math.max(0, self.roll - dt)
    self.jumpBuffer = math.max(0, self.jumpBuffer - dt)

    self.vy -= c.GRAVITY * dt
    self.y += self.vy * dt
    if c.LAVA and self.y <= c.LAVA_LEVEL then
        if self.bounces >= c.LAVA_BOUNCES then
            self:die("lava")
            return
        end
        self.bounces += 1
        if self.bounces == c.LAVA_BOUNCES then
            self.warned = self.time
        end
        self.rebound = true
        self.y, self.vy = c.LAVA_LEVEL + 0.01, c.LAVA_JUMP
        self.grounded, self.sinceGround, self.roll = false, 1, 0
        self:emit("lavaBounce")
    elseif self.vy <= 0 then
        self.rebound = false
    end
    local floor = self:floor()
    if self.y <= floor and self.vy <= 0 then
        if not self.grounded then
            self:emit("land")
        end
        self.y, self.vy = floor, 0
        self.grounded, self.sinceGround = true, 0
    else
        self.grounded = false
        self.sinceGround += dt
    end
    if self.jumpBuffer > 0 and self.sinceGround < 0.08 then
        self.vy = c.JUMP
        self.jumpBuffer, self.roll = 0, 0
        self.grounded, self.sinceGround = false, 1
        self.late = nil
        self:emit("jump")
    end
    if self.late and self.time - self.late.time >= LATE_JUMP then
        self:missBarrier()
        if self.dead then
            return
        end
    end
    self:checkObstacles(prevZ)

    if not self.dead then
        self:checkPickups(prevZ)
    end
end

function Sim:step(dt)
    self.accumulator += math.min(dt, 0.25)
    while self.accumulator >= STEP and not self.dead do
        self.accumulator -= STEP
        self.lastX, self.lastY, self.lastZ = self.x, self.y, self.z
        self:tick(STEP)
    end
    -- position affichee : entre les deux derniers pas, pour que rien ne tremble
    local a = if self.dead then 1 else self.accumulator / STEP
    self.viewX = self.lastX + (self.x - self.lastX) * a
    self.viewY = self.lastY + (self.y - self.lastY) * a
    self.viewZ = self.lastZ + (self.z - self.lastZ) * a
    for i = #self.obstacles, 1, -1 do
        local o = self.obstacles[i]
        if self:nearOf(o) + o.len < self.z - 40 then
            self:removeObstacle(i)
        end
    end
    while self.pathLog[2] and self.pathLog[2].z < self.z - 40 do
        table.remove(self.pathLog, 1)
    end
    self:generate()
end

return Sim
