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
local TRICKS = { "heroL", "wheel", "heroR", "flip" } -- une figure differente a chaque saut

function Moves.new()
    return setmetatable({
        time = 0, phase = 0, lean = 0, leanSpeed = 0, dash = 0, dive = 0, ball = 0,
        land = 0, float = 0, turn = 0, air = 0, airTime = 1, jumps = 0,
        airborne = false, state = "", since = 0,
    }, Moves)
end

-- posing (accueil) : il prend la pose
-- Joue une image : met a jour la pose de `human` et les angles de figure
function Moves:update(human, dt, sim, mode, gravity)
    self.time += dt
    local menu = mode == "menu"
    local gap = if menu or sim.dead then 0 else sim.lane * 9 - sim.viewX

    -- inclinaison : douce, sans rebond
    local steps = math.max(1, math.ceil(dt * 120))
    for _ = 1, steps do
        self.leanSpeed += ((gap * 0.035 - self.lean) * 200 - self.leanSpeed * 29) * dt / steps
        self.lean += self.leanSpeed * dt / steps
    end
    self.dash += (math.clamp(gap / 9, -1, 1) - self.dash) * (1 - math.exp(-dt * 12))
    -- en l'air, il plonge sur le cote : ca part vite et ca revient en douceur
    local side = math.clamp(gap / 4.5, -1, 1)
    self.dive += (side - self.dive) * (1 - math.exp(-dt * (if math.abs(side) > math.abs(self.dive) then 32 else 5)))

    -- roulade : un tour complet vers l'avant
    if sim.roll > 0 and not (menu or sim.dead) then
        self.ball += dt * TAU / 0.6
    elseif self.ball > 0 then -- on finit le tour, ou on revient s'il vient de commencer
        local goal = math.floor(self.ball / TAU + 0.65) * TAU
        self.ball += (goal - self.ball) * (1 - math.exp(-dt * 18))
        if math.abs(goal - self.ball) < 0.05 then
            self.ball = 0
        end
    end

    -- figures
    local airborne = not (menu or sim.dead or sim.grounded)
    if airborne and not self.airborne then
        self.air, self.turn, self.trick = 0, 0, nil
        if sim.vy > 20 then
            self.jumps += 1
            self.trick = TRICKS[(self.jumps - 1) % #TRICKS + 1]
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
        self.turn = if self.trick == "heroL" or self.trick == "heroR" then 0 else TAU * p * p * (3 - 2 * p)
    elseif self.turn > 0 then -- figure interrompue : on finit le tour tres vite
        self.turn += (TAU - self.turn) * (1 - math.exp(-dt * 20))
        if TAU - self.turn < 0.06 then
            self.turn = 0
        end
    end
    self.float += ((if airborne and sim.roll <= 0 then 0.8 else 0) - self.float) * (1 - math.exp(-dt * 12))

    -- pose
    local state, target, rate = "run", nil, 16
    local add = {}
    if menu then
        state, target = if self.posing then "cool" else "menu", if self.posing then POSES.cool(self.time) else POSES.idle(self.time)
    elseif sim.dead then
        state, target, rate = "dead", POSES.down, 9
    elseif sim.roll > 0 then
        state, target, rate = "roll", POSES.ball, 30
    elseif airborne then
        if self.trick and (p < 0.8 or self.trick == "heroL" or self.trick == "heroR") then
            state, target = self.trick, POSES[self.trick]
        else
            state, target, rate = "star", POSES.star, 12
        end
    else
        self.phase += dt * (8.2 + sim.speed * 0.1)
        target, rate = POSES.run(self.phase, math.min(1.2, (sim.speed - 45) / 65)), 40
    end
    if state ~= self.state then
        self.state, self.since = state, 0
    end
    self.since += dt
    rate = math.min(rate, 13 + self.since * 130) -- passage en douceur d'un mouvement a l'autre

    if state == "run" then
        local d, a = self.dash, math.abs(self.dash)
        -- bond de cote
        add.up = 0.6 * a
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

-- Rotation du corps autour de son milieu : plongeon de cote, roue, salto, roulade
function Moves:spinBody(scale)
    local center = CFrame.new(0, 2.4 * scale, 0)
    local spin = CFrame.Angles(0, 0, -self.dive * (0.18 + 1.6 * self.float))
    if self.turn > 0 then
        spin *= if self.trick == "flip" then CFrame.Angles(-self.turn, 0, 0) elseif self.trick == "wheel" then CFrame.Angles(0, 0, -self.turn) else CFrame.new()
    end
    local body = center * spin * center:Inverse()
    if self.ball > 0 then
        local low = CFrame.new(0, 1.35 * scale, -0.3 * scale)
        body *= low * CFrame.Angles(-self.ball, 0, 0) * low:Inverse()
    end
    return body
end

return Moves
