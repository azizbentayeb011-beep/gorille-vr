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
local PLAYER_HALF = 1.2
local STAND_HEIGHT = 5
local ROLL_HEIGHT = 2.2
local STUMBLE_TIME = 6
local TRAIN_APPROACH = 0.5 -- un train mobile avance de 0.5 stud par stud couru
local TRAIN_WAKE = 200 -- il demarre quand le joueur est a cette distance
local HALF_WIDTH = { train = 4, ramp = 4, low = 3.5, high = 3.5 }

-- opts : rng() -> [0,1[ ; durations = {magnet=..}; boards = nombre de skates
function Sim.new(config, opts)
    local self = setmetatable({}, Sim)
    self.cfg = config
    self.rng = opts.rng
    self.durations = opts.durations
    self.boards = opts.boards or 0

    self.time, self.z, self.speed = 0, 0, config.START_SPEED
    self.lane, self.x, self.y, self.vy = 0, 0, 0, 0
    self.grounded, self.sinceGround, self.jumpBuffer = true, 0, 0
    self.roll, self.invuln, self.stumble, self.board = 0, 0, 0, 0
    self.powers = { magnet = 0, sneakers = 0, double = 0, jet = 0 }
    self.score, self.coins = 0, 0
    self.dead = false

    self.obstacles, self.pickups, self.events = {}, {}, {}
    self.nextId = 0
    self.accumulator = 0

    -- Generation : "path" est un couloir toujours franchissable
    self.path = 0
    self.pathLog = {} -- { z, lane, kind } (sert aux tests)
    self.busy = { [-1] = 0, [0] = 0, [1] = 0 }
    self.rowZ, self.nextRow = 0, 110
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
    local p = { id = self.nextId, kind = kind, lane = lane, z = z, y = y, power = power, pull = 0 }
    table.insert(self.pickups, p)
    self:emit("spawn", p)
end

function Sim:addBarrier(lane, z)
    local c = self.cfg
    if self.rng() < 0.55 then
        return self:addObstacle("low", lane, z, 1.5, 0, c.LOW_TOP)
    end
    return self:addObstacle("high", lane, z, 1.5, c.HIGH_BOTTOM, c.HIGH_TOP)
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
        for d = 6, len - 6, 6 do
            self:addPickup("coin", lane, z + d, c.TRAIN_HEIGHT + 2.5)
        end
        self.busy[lane] = z + len
    elseif r < 0.65 and z > 700 then
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color, moving = true })
        -- il arrive de plus loin : ce qu'il traverse doit rester vide
        self.busy[lane] = z + len + TRAIN_WAKE * TRAIN_APPROACH + 10
    else
        self:addObstacle("train", lane, z, len, 0, c.TRAIN_HEIGHT, { cars = cars, color = color })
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
    if rng() < 0.6 then
        kind = self:addBarrier(path, z).kind
    end
    table.insert(self.pathLog, { z = z, lane = path, kind = kind })

    -- 2. Les autres couloirs (le milieu d'abord)
    for _, lane in { 0, -1, 1 } do
        -- il faut le temps de retomber d'un toit avant l'obstacle suivant
        if lane ~= path and self.busy[lane] + self.speed * 0.55 <= z then
            local r = rng()
            -- pas de cul-de-sac derriere un train au milieu
            local trapped = lane ~= 0 and path == -lane and self.busy[0] > z
            if r < 0.6 then
                self:addTrain(lane, z, trapped)
            elseif r < 0.85 then
                self:addBarrier(lane, z)
            end
        end
    end

    -- 3. Mangues et bonus sur le couloir sur
    local from = if path == oldPath then prev + 14 else (prev + z) / 2
    if z >= self.nextPower then
        local powers = self.cfg.POWERS
        self:addPickup("power", path, (prev + z) / 2, 3, powers[1 + math.floor(rng() * #powers)].Id)
        self.nextPower = z + 500 + rng() * 400
    elseif rng() < 0.65 then
        local d = from
        while d <= z - 16 do
            self:addPickup("coin", path, d, 2.5)
            d += 6
        end
    end
    if kind == "low" and rng() < 0.7 then
        for i = -2, 2 do
            self:addPickup("coin", path, z + i * 6, 8.5 - i * i * 1.3)
        end
    end

    self.rowZ = z
    self.nextRow = z + math.max(55, self.speed * 1.05)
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

function Sim:touches(o, near)
    return self.z >= near
        and self.z <= near + o.len
        and math.abs(self.x - o.lane * self.cfg.LANE_WIDTH) < HALF_WIDTH[o.kind] + PLAYER_HALF
end

function Sim:floor()
    local best = 0
    for _, o in self.obstacles do
        if o.kind == "train" or o.kind == "ramp" then
            local near = self:nearOf(o)
            if self:touches(o, near) then
                local top = surfaceOf(o, near, self.z)
                if self.y >= top - STEP_UP then
                    best = math.max(best, top)
                end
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
end

function Sim:die(reason)
    self.dead = true
    self.deathReason = reason
    self:emit("crash")
end

-- Renvoie true si la course continue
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
        self.board = 0
        self.invuln = 2
        self:clearAhead(120)
        self:emit("boardBreak")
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
                blocked = self.y < o.top and self.y + height > o.bottom
            end
            if blocked then
                self:hit(o, prevZ >= self:nearOf(o, prevZ))
                return -- la liste a pu changer
            end
        end
    end
end

function Sim:collect(p)
    if p.kind == "coin" then
        self.coins += 1
        self:emit("coin", p)
        return
    end
    self.powers[p.power] = self.durations[p.power]
    self:emit("power", p)
    if p.power == "jet" then
        self.roll, self.grounded = 0, false
        -- une trainee de mangues dans le ciel
        local lane, z = self.lane, self.z + 50
        local finish = self.z + self.speed * self.durations.jet
        while z < finish do
            for _ = 1, 8 do
                self:addPickup("coin", lane, z, self.cfg.JET_HEIGHT + 2.5)
                z += 7
            end
            z += 12
            lane = math.clamp(lane + (if self.rng() < 0.5 then -1 else 1), -1, 1)
        end
    end
end

function Sim:checkPickups(prevZ, dt)
    local center = self.y + 2.5
    local taken = {}
    for i = #self.pickups, 1, -1 do
        local p = self.pickups[i]
        local near = p.z >= prevZ - 2.5 and p.z <= self.z + 2.5
        if p.pull > 0 then
            p.pull += dt * 5
        elseif
            self.powers.magnet > 0
            and p.kind == "coin"
            and p.z < self.z + 35
            and p.z > self.z - 3
            and math.abs(p.y - center) < 14
        then
            p.pull = dt
        end
        if
            p.pull >= 1
            or (near and math.abs(p.lane * self.cfg.LANE_WIDTH - self.x) < 3.2 and math.abs(p.y - center) < 3.8)
        then
            table.remove(self.pickups, i)
            self:emit("remove", p)
            table.insert(taken, p)
        elseif p.pull <= 0 and p.z < self.z - 15 then
            table.remove(self.pickups, i)
            self:emit("remove", p)
        end
    end
    for _, p in taken do
        self:collect(p)
    end
end

function Sim:tick(dt)
    local c = self.cfg
    self.time += dt
    self.speed = math.min(c.MAX_SPEED, c.START_SPEED + self.time * c.ACCEL)
    local prevZ = self.z
    self.z += self.speed * dt
    self.score += self.speed * dt * (if self.powers.double > 0 then 2 else 1)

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

    self:checkPickups(prevZ, dt)
end

function Sim:step(dt)
    self.accumulator += math.min(dt, 0.25)
    while self.accumulator >= STEP and not self.dead do
        self.accumulator -= STEP
        self:tick(STEP)
    end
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
