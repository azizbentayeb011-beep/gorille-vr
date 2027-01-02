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
local PLAYER_HALF = 1.05
local STAND_HEIGHT = 4.2
local ROLL_HEIGHT = 2
local COIN_RADIUS = 1.15
local LOW_COIN, HIGH_COIN = 1.6, 4.7 -- hauteur des pieces a sauter / sous lesquelles glisser
local STUMBLE_TIME = 6
local TRAIN_APPROACH = 0.5 -- un train mobile avance de 0.5 stud par stud couru
local TRAIN_WAKE = 200 -- il demarre quand le joueur est a cette distance
local HALF_WIDTH = { train = 4, ramp = 4, low = 4, high = 4 }

-- opts : rng() -> [0,1[ ; durations = {repel=..}; boards = nombre de skates
function Sim.new(config, opts)
    local self = setmetatable({}, Sim)
    self.cfg = config
    self.rng = opts.rng
    self.durations = opts.durations
    self.boards = opts.boards or 0

    -- time est le minuteur : il s'arrete des que dead est vrai
    self.time, self.z = 0, 0
    self.lastX, self.lastY, self.lastZ = 0, 0, 0
    self.viewX, self.viewY, self.viewZ = 0, 0, 0
    self.clean, self.stopped = 0, false -- minuteur : temps sans toucher une piece
    self.cruise, self.speed = config.START_SPEED, config.START_SPEED -- vitesse normale, vitesse reelle
    self.lane, self.x, self.y, self.vy = 0, 0, 0, 0
    self.grounded, self.sinceGround, self.jumpBuffer = true, 0, 0
    self.roll, self.invuln, self.stumble, self.board = 0, 0, 0, 0
    self.powers = { repel = 0, sneakers = 0, slow = 0, jet = 0 }
    self.dead = false

    self.obstacles, self.pickups, self.events = {}, {}, {}
    self.nextId = 0
    self.accumulator = 0

    -- Generation : "path" est un couloir toujours franchissable
    self.path = 0
    self.pathLog = {} -- { z, lane, kind } (sert aux tests)
    self.busy = { [-1] = 0, [0] = 0, [1] = 0 }
    self.rowZ, self.nextRow = 0, 150
    self.nextPower = 350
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

function Sim:addPickup(kind, lane, z, y, power)
    self.nextId += 1
    local p = { id = self.nextId, kind = kind, lane = lane, z = z, y = y, power = power, push = 0 }
    table.insert(self.pickups, p)
    self:emit("spawn", p)
end

function Sim:addBarrier(lane, z)
    local c = self.cfg
    if self.rng() < 0.55 then
        return self:addObstacle("low", lane, z, c.BARRIER_LENGTH, 0, c.LOW_TOP)
    end
    return self:addObstacle("high", lane, z, c.BARRIER_LENGTH, c.HIGH_BOTTOM, c.HIGH_TOP)
end

-- Pieces en travers du chemin : il faut sauter ou glisser, comme une barriere
function Sim:addCoinHurdle(lane, z)
    if self.rng() < 0.5 then
        self:addPickup("coin", lane, z, LOW_COIN)
        return "low"
    end
    self:addPickup("coin", lane, z, HIGH_COIN)
    self:addPickup("coin", lane, z, HIGH_COIN + 2.6)
    return "high"
end

-- Rangees de pieces sur le toit d'un train : a sauter (basses) ou a passer en
-- glissade (hautes), avec le temps de retomber entre deux.
function Sim:addRoofCoins(lane, z, len)
    local roof = self.cfg.TRAIN_HEIGHT
    local d = math.min(math.max(20, self.cruise * 0.4), len / 2)
    while d <= len - 12 do
        if self.rng() < 0.6 then
            for k = -1, 1 do
                self:addPickup("coin", lane, z + d + k * 3.5, roof + LOW_COIN)
            end
        else
            for k = -1, 1, 2 do
                self:addPickup("coin", lane, z + d + k * 2, roof + HIGH_COIN)
                self:addPickup("coin", lane, z + d + k * 2, roof + HIGH_COIN + 2.6)
            end
        end
        d += math.max(38, self.cruise * 1.05)
    end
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
    elseif r < 0.65 and z > 700 then
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color, moving = true })
        -- il arrive de plus loin : ce qu'il traverse doit rester vide
        self.busy[lane] = z + len + TRAIN_WAKE * TRAIN_APPROACH + 10
    else
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color })
        self:addRoofCoins(lane, z, len)
        self.busy[lane] = z + len
    end
end

function Sim:generateRow()
    local prev, z = self.rowZ, self.nextRow
    local rng = self.rng

    -- 1. Le couloir sur : il ne bouge que vers un couloir libre
    local oldPath = self.path
    local options = {}
    for _, lane in { oldPath - 1, oldPath + 1 } do
        if lane >= -1 and lane <= 1 and self.busy[lane] <= prev + 6 then
            table.insert(options, lane)
        end
    end
    if #options > 0 and rng() < 0.5 then
        self.path = options[1 + math.floor(rng() * #options)]
    end
    local path = self.path

    local kind = "none"
    local choice = rng()
    if choice < 0.4 then
        kind = self:addBarrier(path, z).kind
    elseif choice < 0.8 then
        kind = self:addCoinHurdle(path, z)
    end
    table.insert(self.pathLog, { z = z, lane = path, kind = kind })

    local busy = table.clone(self.busy) -- avant les trains de cette rangee

    -- 2. Les autres couloirs (le milieu d'abord)
    for _, lane in { 0, -1, 1 } do
        -- il faut le temps de retomber d'un toit avant l'obstacle suivant
        if lane ~= path and self.busy[lane] + self.cruise * 0.55 <= z then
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
    local wall = math.min(0.9, 0.45 + z / 12000)
    local start = prev + math.max(33, self.cruise * 0.6)
    for lane = -1, 1 do
        if lane ~= path and rng() < wall then
            -- apres un train, il faut le temps de retomber du toit
            local d = math.max(start, busy[lane] + self.cruise * 0.55)
            while d <= z - 9 do
                self:addPickup("coin", lane, d, 2.5)
                d += 6
            end
        end
    end
    if z >= self.nextPower then
        local powers = self.cfg.POWERS
        self:addPickup("power", path, (prev + z) / 2, 3, powers[1 + math.floor(rng() * #powers)].Id)
        self.nextPower = z + 500 + rng() * 400
    end

    self.rowZ = z
    self.nextRow = z + math.max(55, self.cruise * 1.05)
end

function Sim:generate()
    while self.nextRow < self.z + self.cfg.VIEW do
        self:generateRow()
    end
end

-- ===== Commandes du joueur =====

function Sim:move(dir)
    if not self.dead then
        self.lane = math.clamp(self.lane + dir, -1, 1)
    end
end

function Sim:jump()
    self.jumpBuffer = 0.15
end

function Sim:slide()
    if self.dead or self.powers.jet > 0 then
        return
    end
    self.roll = self.cfg.ROLL_TIME
    self.jumpBuffer = 0
    if not self.grounded then
        self.vy = math.min(self.vy, -90)
    end
    self:emit("roll")
end

function Sim:useBoard()
    if self.dead or self.board > 0 or self.boards <= 0 then
        return false
    end
    self.boards -= 1
    self.board = self.cfg.BOARD_TIME
    self:emit("board")
    return true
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

-- On se pose aussi sur les barrieres, mais il faut arriver presque au-dessus
local function stepOf(o)
    return if o.kind == "train" or o.kind == "ramp" then STEP_UP else 1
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

function Sim:clearAhead(distance)
    for i = #self.obstacles, 1, -1 do
        if self:nearOf(self.obstacles[i]) < self.z + distance then
            self:removeObstacle(i)
        end
    end
    for i = #self.pickups, 1, -1 do
        local p = self.pickups[i]
        if p.kind == "coin" and p.z < self.z + distance then
            self:removePickup(i)
        end
    end
end

function Sim:die(reason)
    self.dead = true
    self.deathReason = reason
    self:emit("crash")
end

-- Le skate encaisse le choc a la place du joueur
function Sim:breakBoard()
    self.board = 0
    self.invuln = 2
    self:clearAhead(120)
    self:emit("boardBreak")
end

function Sim:hit(o, lateral)
    if lateral then
        -- cogne sur le cote : renvoye dans le couloir d'ou il vient
        local center = o.lane * self.cfg.LANE_WIDTH
        local side = if self.x < center then -1 else 1
        self.x = center + side * (HALF_WIDTH[o.kind] + PLAYER_HALF + 0.05)
        self.lane = math.clamp(o.lane + side, -1, 1)
        if self.invuln > 0 then
            return
        end
        if self.board <= 0 then
            if self.stumble > 0 then
                self:die("caught")
            else
                self.stumble = STUMBLE_TIME
                self:emit("stumble")
            end
            return
        end
    end
    if self.invuln > 0 then
        self:clearAhead(20)
    elseif self.board > 0 then
        self:breakBoard()
    else
        self:die("crash")
    end
end

function Sim:checkObstacles(prevZ)
    local height = if self.roll > 0 then ROLL_HEIGHT else STAND_HEIGHT
    for _, o in self.obstacles do
        local near = self:nearOf(o)
        if self:touches(o, near) then
            local blocked
            if o.kind == "train" or o.kind == "ramp" then
                blocked = self.y < surfaceOf(o, near, self.z) - STEP_UP
            else
                blocked = self.y < o.top - stepOf(o) and self.y + height > o.bottom
            end
            if blocked then
                self:hit(o, prevZ >= self:nearOf(o, prevZ))
                return -- la liste a pu changer
            end
        end
    end
end

function Sim:takePower(p)
    self.powers[p.power] = self.durations[p.power]
    self:emit("power", p)
    if p.power == "jet" then
        self.roll, self.grounded = 0, false
    end
end

-- Toucher une piece arrete le minuteur et finit la course
function Sim:touchCoin(p)
    if self.invuln > 0 then
        return
    end
    self:emit("coin", p)
    if self.stopped then
        return -- le minuteur est deja arrete : plus rien a perdre
    elseif self.board > 0 then
        self:breakBoard()
    else
        self.stopped = true -- le minuteur s'arrete, la course continue
        self:emit("timerStop")
    end
end

function Sim:checkPickups(prevZ, dt)
    local height = if self.roll > 0 then ROLL_HEIGHT else STAND_HEIGHT
    local touched
    for i = #self.pickups, 1, -1 do
        local p = self.pickups[i]
        local side = math.abs(p.lane * self.cfg.LANE_WIDTH - self.x)
        if p.push > 0 then
            -- repoussee par l'anti-aimant : elle s'envole, sans danger
            p.push += dt * 4
            if p.push >= 1 then
                self:removePickup(i)
            end
        elseif p.z < self.z - 15 then
            self:removePickup(i)
        elseif p.kind == "power" then
            if p.z >= prevZ - 2.5 and p.z <= self.z + 2.5 and side < 3.2 and math.abs(p.y - self.y - 2.5) < 3.8 then
                self:removePickup(i)
                self:takePower(p)
            end
        elseif self.powers.repel > 0 and p.z < self.z + 45 and p.z > self.z then
            p.push = dt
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
    self.cruise = math.min(c.MAX_SPEED, c.START_SPEED + self.time * c.ACCEL)
    self.speed = self.cruise * (if self.powers.slow > 0 then c.SLOW_FACTOR else 1)
    local prevZ = self.z
    self.z += self.speed * dt

    local target = self.lane * c.LANE_WIDTH
    local maxMove = c.LANE_CHANGE_SPEED * (0.7 + 0.5 * self.speed / c.MAX_SPEED) * dt
    self.x += math.clamp(target - self.x, -maxMove, maxMove)

    -- minuteurs
    self.roll = math.max(0, self.roll - dt)
    self.invuln = math.max(0, self.invuln - dt)
    self.stumble = math.max(0, self.stumble - dt)
    self.jumpBuffer = math.max(0, self.jumpBuffer - dt)
    if self.board > 0 then
        self.board = math.max(0, self.board - dt)
        if self.board == 0 then
            self:emit("boardEnd")
        end
    end
    local flying = self.powers.jet > 0
    for id, left in self.powers do
        self.powers[id] = math.max(0, left - dt)
    end

    if flying then
        self.vy = 0
        self.y += (c.JET_HEIGHT - self.y) * math.min(1, dt * 5)
        self.grounded, self.sinceGround = false, 1
        if self.powers.jet <= 0 then
            self.invuln = 2.5 -- le temps d'atterrir tranquillement
        end
    else
        self.vy -= c.GRAVITY * dt
        self.y += self.vy * dt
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
            self.vy = if self.powers.sneakers > 0 then c.SUPER_JUMP else c.JUMP
            self.jumpBuffer, self.roll = 0, 0
            self.grounded, self.sinceGround = false, 1
            self:emit("jump")
        end
        self:checkObstacles(prevZ)
    end

    if not self.dead then
        self:checkPickups(prevZ, dt)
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
