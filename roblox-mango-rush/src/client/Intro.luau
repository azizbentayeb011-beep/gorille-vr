--[[
    COIN RUNNER - petit film d'introduction, joue une seule fois.
    Copie de web/intro.js. Il pilote une vraie course (Sim) et dit ou mettre
    la camera. Positions : Vector3(x, hauteur, distance derriere le coureur).
]]
local Intro = {}
Intro.__index = Intro

local PI = math.pi
local START, WAVE = 600, 60
local V = Vector3.new

local function smooth(a, b, t)
    local k = math.clamp((t - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)
end

local function mix(a, b, k)
    return a + (b - a) * k
end

function Intro.new(sim)
    local self = setmetatable({ sim = sim, t = 0, run = 0, ending = 0, sounds = {}, text = "" }, Intro)
    sim.generate = function() end
    for i = #sim.obstacles, 1, -1 do
        sim:removeObstacle(i)
    end
    for i = #sim.pickups, 1, -1 do
        sim:removePickup(i)
    end
    sim.z, sim.lastZ, sim.viewZ = START, START, START
    sim:addObstacle("low", 0, START + 58, sim.cfg.BARRIER_LENGTH, 0, sim.cfg.LOW_TOP)
    -- pieces du film : affichees, mais inconnues du jeu, donc impossibles a toucher
    for _ = 0, WAVE do
        sim:addPickup("coin", 0, START, -100)
    end
    self.coins = sim.pickups
    sim.pickups = {}
    self:update(0)
    return self
end

function Intro:update(dt)
    local sim, before = self.sim, self.t
    self.t += dt
    local t = self.t
    local function cue(at, name)
        if before < at and t >= at then
            table.insert(self.sounds, name)
        end
    end
    cue(3.3, "ting")
    cue(3.62, "ting")
    cue(4.3, "wave")
    cue(6.1, "start")

    -- la course : salto au ralenti par-dessus la barriere
    local step = dt
    if t > 6.1 then
        if not self.jumped and self.run >= 1 then
            self.jumped = true
            sim:jump()
        end
        local flying = self.jumped and not self.landed
        if flying then
            step = dt * 0.42
        end
        self.run += step
        sim:step(step)
        if flying and self.run > 1.1 and sim.grounded then
            self.landed = true
        end
        if self.landed then
            if self.ending < 0.3 and self.ending + dt >= 0.3 then
                table.insert(self.sounds, "title")
            end
            self.ending += dt
        end
    end
    self.step = step
    self.still = t < 5.8
    self.yaw = PI * (1 - smooth(5.6, 6.05, t))
    self.title = self.ending >= 0.3
    self.done = self.ending > 2

    -- l'agent et la vague de pieces arrivent par derriere
    local back
    if self.landed then
        back = mix(9, 4, smooth(0, 0.8, self.ending))
    elseif t < 6.1 then
        back = mix(70, 15, smooth(4.2, 6.1, t))
    else
        back = mix(15, 9, smooth(0, 1.2, self.run))
    end
    -- apres le saut il passe du cote oppose a la camera (hors champ)
    self.guard = if t >= 4.3 then { x = if self.landed then -3.6 else 3.6, back = back } else nil
    for n, c in self.coins do
        local i = n - 1
        if i == 0 then -- la premiere piece tombe du ciel et rebondit
            local k = t - 2.85
            c.lane = -0.22
            c.y = if k < 0 then -100
                elseif k < 0.45 then 1.7 + 14 * (1 - (k / 0.45) ^ 2)
                elseif k < 0.77 then 1.7 + 2.4 * math.sin((k - 0.45) / 0.32 * PI)
                else 1.7
            c.z = START - 1.2
        else
            local a = i * 2.4
            c.lane = math.sin(a * 1.7) * 1.25
            c.y = if t < 4.3 then -100 else 1.6 + i * 7 % 10 + math.sin(t * 5 + a) * 0.8
            c.z = sim.viewZ - math.max(back + 6, 18) - (i * 13 % WAVE) * 0.75
        end
    end

    -- plans de camera
    self.shift = -1
    if t < 2.8 then -- du ciel jusqu'au perso
        local k = smooth(0, 2.7, t)
        self.eye = V(0, 36, 62):Lerp(V(-1.4, 3.6, 10), k)
        self.look = V(0, 14, -40):Lerp(V(0, 2.9, 0), k)
        self.fov = mix(60, 42, k)
    elseif t < 4.3 then -- gros plan
        self.eye = V(0.9, 3.7, 6.6):Lerp(V(0.6, 3.6, 5.6), smooth(2.8, 4.3, t))
        self.look = V(-0.7, 3, 0)
        self.fov = 46
    elseif t < 6.1 then -- ce qu'il voit
        self.eye = V(-2.8, 5, -8):Lerp(V(-2.4, 4.4, -6.5), smooth(4.3, 6.1, t))
        self.look = V(1.6, 3.6, 20)
        self.fov = 58
        self.shift = -4
    elseif not self.jumped then -- il fonce vers nous
        self.eye = V(4.6, 2.6, -11)
        self.look = V(0.9, 2.7, 6)
        self.fov = 56
        self.shift = -4
    elseif not self.landed then -- salto vu de cote
        self.eye = V(10, 3, -6):Lerp(V(9, 5, 7), smooth(1, 1.75, self.run))
        self.look = V(0, 2.6 + sim.viewY * 0.75, 0)
        self.fov = 54
        self.shift = -2
    else -- on passe derriere lui : la camera du jeu
        local k = smooth(0, 1, self.ending)
        self.eye = V(9, 5, 7):Lerp(V(0, 9.2, 13.5), k)
        self.look = V(0, 2.6, 0):Lerp(V(0, 3, -22), k)
        self.fov = mix(54, 64, k)
    end

    self.text = if t > 0.5 and t < 2.6 then "Une ville tranquille…"
        elseif t > 2.9 and t < 4.2 then "…jusqu'à la première pièce."
        elseif t > 4.5 and t < 6 then "Surtout, n'en touche aucune !"
        elseif t > 6.1 and not self.jumped then "Cours !"
        else ""
end

return Intro
