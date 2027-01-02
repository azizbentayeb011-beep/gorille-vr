--[[
    COIN RUNNER - style des mouvements
    Choisit la pose selon la course et ajoute ce qui rend le perso leger :
    figures en l'air, bond de cote, amorti a l'atterrissage, inclinaison douce.
    Meme logique que la classe Moves de web/humain.js.
]]
local Human = require(script.Parent:WaitForChild("Human"))
local POSES = Human.POSES

local Moves = {}
Moves.__index = Moves

local TAU = math.pi * 2
local TRICKS = { "grab", "spin", "flip" } -- une figure differente a chaque saut
local BOARD_TRICKS = { "kickflip", "spin" }

function Moves.new()
    return setmetatable({
        time = 0, phase = 0, lean = 0, leanSpeed = 0, dash = 0,
        land = 0, float = 0, slope = 0, lastY = 0, lastZ = 0, turn = 0, air = 0, airTime = 1, jumps = 0,
        airborne = false, state = "", since = 0,
    }, Moves)
end

-- Joue une image : met a jour la pose de `human` et les angles de figure
function Moves:update(human, dt, sim, mode, gravity)
    self.time += dt
    local menu = mode == "menu"
    local flying = sim.powers.jet > 0
    local boarding = sim.board > 0 and not flying
    local gap = if menu or sim.dead then 0 else sim.lane * 9 - sim.viewX

    -- inclinaison : douce, sans rebond
    local steps = math.max(1, math.ceil(dt * 120))
    for _ = 1, steps do
        self.leanSpeed += ((gap * 0.035 - self.lean) * 200 - self.leanSpeed * 29) * dt / steps
        self.lean += self.leanSpeed * dt / steps
    end
    self.dash += (math.clamp(gap / 9, -1, 1) - self.dash) * (1 - math.exp(-dt * 12))

    -- figures
    local airborne = not (menu or sim.dead or flying or sim.grounded)
    if airborne and not self.airborne then
        self.air, self.turn, self.trick = 0, 0, nil
        if sim.vy > 20 then
            self.jumps += 1
            local list = if boarding then BOARD_TRICKS else TRICKS
            self.trick = list[(self.jumps - 1) % #list + 1]
            self.airTime = 2 * sim.vy / gravity
        end
    elseif self.airborne and sim.grounded and not sim.dead then
        self.land = 1
    end
    self.airborne = airborne
    self.land = math.max(0, self.land - dt * 5)
    local p = 1
    if airborne and sim.roll <= 0 and self.trick then
        self.air += dt
        p = math.min(1, self.air / (self.airTime * 0.72))
        self.turn = if self.trick == "grab" then 0 else TAU * p * p * (3 - 2 * p)
    elseif self.turn > 0 then -- figure interrompue : on finit le tour tres vite
        self.turn += (TAU - self.turn) * (1 - math.exp(-dt * 20))
        if TAU - self.turn < 0.06 then
            self.turn = 0
        end
    end
    self.float += ((if airborne and sim.roll <= 0 then 0.8 else 0) - self.float) * (1 - math.exp(-dt * 12))

    -- pente du sol (rampes), pour poser les quatre roues du skate
    local ahead = sim.viewZ - self.lastZ
    if ahead > 0.01 or ahead < 0 then
        local rise = if airborne or ahead < 0 then 0 else math.atan2(sim.viewY - self.lastY, ahead)
        self.slope += (math.clamp(rise, 0, 0.7) - self.slope) * (1 - math.exp(-dt * 25))
        self.lastY, self.lastZ = sim.viewY, sim.viewZ
    end

    -- pose
    local state, target, rate = "run", nil, 16
    local add = {}
    if menu then
        state, target = "menu", POSES.idle(self.time)
    elseif sim.dead then
        state, target, rate = "dead", POSES.down, 9
    elseif flying then
        state, target, rate = "fly", POSES.fly(self.time), 9
    elseif sim.roll > 0 then
        state, target, rate = "roll", if boarding then POSES.crouch else POSES.slide, 24
    elseif airborne then
        if p < 0.8 and self.trick then
            state, target = self.trick, if boarding then POSES.ollie else POSES[self.trick]
        else
            state, target, rate = "fall", if boarding then POSES.skate(self.time) else POSES.fall, 12
        end
    elseif boarding then
        state, target, rate = "skate", POSES.skate(self.time), 12
    else
        self.phase += dt * (10 + sim.speed * 0.06)
        target, rate = POSES.run(self.phase, (sim.speed - 45) / 65), 40
    end
    if state ~= self.state then
        self.state, self.since = state, 0
    end
    self.since += dt
    rate = math.min(rate, 13 + self.since * 130) -- passage en douceur d'un mouvement a l'autre

    if state == "run" or state == "skate" then
        local d, a = self.dash, math.abs(self.dash)
        -- bond de cote
        add.up = (if state == "run" then 0.6 else 0.15) * a
        add.outL, add.outR = 0.5 * a, 0.5 * a
        add.bend, add.look = -0.14 * d, -0.25 * d
        -- amorti
        local soft = self.land * self.land
        add.kneeL, add.kneeR = 0.7 * soft, 0.7 * soft
        add.hipL, add.hipR = 0.4 * soft, 0.4 * soft
        add.spine = -0.16 * soft
    end
    human:blend(target, dt, rate, add)
end

-- Rotation du corps pendant une figure, autour du bassin
function Moves:spinBody(scale)
    if self.turn <= 0 then
        return CFrame.new()
    elseif self.trick == "flip" then
        local center = CFrame.new(0, 2.7 * scale, 0)
        return center * CFrame.Angles(-self.turn, 0, 0) * center:Inverse()
    elseif self.trick == "spin" then
        return CFrame.Angles(0, self.turn, 0)
    end
    return CFrame.new()
end

-- Rotation de la planche
function Moves:spinBoard()
    if self.turn <= 0 then
        return CFrame.new()
    elseif self.trick == "kickflip" then
        return CFrame.Angles(0, 0, self.turn)
    end
    return CFrame.Angles(0, self.turn, 0)
end

return Moves
