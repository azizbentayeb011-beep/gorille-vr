--[[
    MANGO RUSH - le coureur
    Un humain (voir Human), son skate et son jetpack, selon l'etat de la course.
]]
local Human = require(script.Parent:WaitForChild("Human"))

local Runner = {}
Runner.__index = Runner

local C = Color3.fromRGB
-- Change les couleurs ici pour changer de tenue
local LOOK = {
    -- un adolescent : plus petit, plus mince, capuche sur la tete
    scale = 0.84, girth = 0.86, headSize = 1.1, young = true, hood = true,
    skin = C(204, 154, 124), hair = C(44, 31, 24), eyes = C(84, 58, 38),
    top = C(150, 42, 38), topDark = C(104, 28, 27),
    pants = C(44, 56, 80), pantsWorn = C(104, 122, 150),
    shoe = C(38, 40, 44), sole = C(226, 224, 216),
}

local function gadget(size, color, material)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.Size, p.Color, p.Material = size, color, material or Enum.Material.SmoothPlastic
    return p
end

function Runner.new(parent)
    local self = setmetatable({}, Runner)
    self.parent = parent
    self.lean, self.phase, self.time = 0, 0, 0
    self.human = Human.new(LOOK, parent)

    -- skate : planche, grip, bouts releves, roues
    local wood, grip, steel = Color3.fromRGB(150, 104, 62), Color3.fromRGB(30, 30, 32), Color3.fromRGB(150, 154, 160)
    self.skate, self.jet = {}, {}
    local function add(list, p, x, y, z, angles)
        table.insert(list, { part = p, offset = CFrame.new(x, y, z) * (angles or CFrame.new()) })
        return p
    end
    local flat = CFrame.Angles(0, 0, math.pi / 2)
    add(self.skate, gadget(Vector3.new(1.4, 0.13, 3), wood, Enum.Material.Wood), 0, 0, 0)
    add(self.skate, gadget(Vector3.new(1.35, 0.05, 3), grip, Enum.Material.Asphalt), 0, 0.09, 0)
    for side = -1, 1, 2 do
        add(self.skate, gadget(Vector3.new(1.4, 0.13, 0.9), wood, Enum.Material.Wood), 0, 0.14, side * 1.88, CFrame.Angles(-side * 0.35, 0, 0))
        add(self.skate, gadget(Vector3.new(1, 0.18, 0.3), steel, Enum.Material.Metal), 0, -0.2, side * 1.05)
        for wheel = -1, 1, 2 do
            local w = add(self.skate, gadget(Vector3.new(0.35, 0.55, 0.55), Color3.fromRGB(222, 214, 196)), wheel * 0.55, -0.28, side * 1.05)
            w.Shape = Enum.PartType.Cylinder
        end
        -- jetpack : reservoir, tuyere, flamme
        local tank = add(self.jet, gadget(Vector3.new(2, 0.85, 0.85), Color3.fromRGB(176, 180, 184), Enum.Material.Metal), side * 0.5, 0.3, 1, flat)
        tank.Shape = Enum.PartType.Cylinder
        tank.Reflectance = 0.15
        local cap = add(self.jet, gadget(Vector3.new(0.85, 0.85, 0.85), Color3.fromRGB(156, 40, 34), Enum.Material.Metal), side * 0.5, 1.3, 1)
        cap.Shape = Enum.PartType.Ball
        local nozzle = add(self.jet, gadget(Vector3.new(0.5, 0.6, 0.6), grip, Enum.Material.Metal), side * 0.5, -0.9, 1, flat)
        nozzle.Shape = Enum.PartType.Cylinder
        local fire = Instance.new("Fire")
        fire.Size, fire.Heat = 3, -12
        fire.Parent = nozzle
    end
    add(self.jet, gadget(Vector3.new(1.3, 1.1, 0.3), grip, Enum.Material.Leather), 0, 0.2, 0.65)

    return self
end

-- mode : "menu", "run", "pause", "over"
function Runner:update(dt, sim, worldZ, mode)
    local human, POSES = self.human, Human.POSES
    local flying = sim.powers.jet > 0
    local boarding = sim.board > 0 and not flying
    if mode ~= "pause" then
        self.time += dt
        self.lean += ((sim.lane * 9 - sim.x) * 0.05 - self.lean) * math.min(1, dt * 14)

        local target, rate = nil, 16
        if mode == "menu" then
            target = POSES.idle(self.time)
        elseif sim.dead then
            target, rate = POSES.down, 9
        elseif flying then
            target, rate = POSES.fly, 8
        elseif sim.roll > 0 then
            target, rate = POSES.slide, 22
        elseif boarding then
            target, rate = POSES.skate, 12
        elseif not sim.grounded then
            target = if sim.vy > 0 then POSES.jump else POSES.fall
        else
            self.phase += dt * (9 + sim.speed * 0.06)
            target, rate = POSES.run(self.phase, (sim.speed - 45) / 65), 40
        end
        human:blend(target, dt, rate)
    end

    local lift = if boarding then 0.9 else 0
    local base = CFrame.new(sim.x, sim.y + lift, worldZ) * CFrame.Angles(0, -self.lean, -self.lean * 0.5)
    if mode == "menu" then
        base *= CFrame.Angles(0, math.pi, 0)
    end
    -- hauteur du bassin imposee quand les pieds ne touchent pas le sol
    local fixed = nil
    if flying then
        fixed = 2.6
    elseif sim.dead and mode ~= "menu" then
        fixed = math.max(0.42, 2.7 - (self.fallen or 0) * 7)
        self.fallen = (self.fallen or 0) + (if mode == "pause" then 0 else dt)
    elseif sim.roll > 0 and sim.grounded then
        fixed = 0.5
    end
    if not sim.dead then
        self.fallen = 0
    end
    human:place(base, fixed)

    -- clignote quand on est invincible
    human:setFaded(sim.invuln > 0 and not sim.dead and math.floor(os.clock() * 12) % 2 == 0)

    local function show(list, visible, origin)
        for _, item in list do
            item.part.Parent = if visible then self.parent else nil
            if visible then
                item.part.CFrame = origin * item.offset
            end
        end
    end
    show(self.skate, boarding, CFrame.new(sim.x, sim.y + 0.8, worldZ) * CFrame.Angles(0, -self.lean, -self.lean))
    show(self.jet, flying, human.bones.spine and human.bones.spine * CFrame.new(0, 0.65, -0.2))
end

return Runner
