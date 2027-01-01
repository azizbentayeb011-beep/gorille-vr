--[[
    COIN RUNNER - le coureur
    Un humain (voir Human), son skate et son jetpack, selon l'etat de la course.
]]
local Human = require(script.Parent:WaitForChild("Human"))
local Body = require(script.Parent:WaitForChild("Body"))

local Runner = {}
Runner.__index = Runner

local C = Color3.fromRGB
-- Change les couleurs ici pour changer de tenue
local ORANGE, VIOLET = C(255, 106, 32), C(150, 60, 255)
local LOOK = {
    -- un adolescent streetwear : sweat oversize, cargo, grosses baskets, casque
    scale = 0.88, girth = 1.06, shoulders = 1.04, headSize = 1.12, young = true, hood = true, cargo = true,
    topWide = 1.1, pantsWide = 1.1, shoeSize = 1.28,
    skin = C(208, 156, 124), hair = C(40, 28, 22), eyes = C(84, 58, 38),
    top = C(236, 232, 224), topDark = C(34, 35, 41), yoke = C(34, 35, 41), accent = ORANGE,
    pants = C(52, 56, 66), pantsWorn = C(78, 84, 98),
    shoe = C(236, 234, 228), sole = C(250, 248, 242),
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
    -- planche simple, remplacee par la planche galbee si Roblox accepte le maillage
    local simple = {
        add(self.skate, gadget(Vector3.new(1.15, 0.12, 2.9), grip), 0, 0, 0),
        add(self.skate, gadget(Vector3.new(0.16, 0.13, 2.9), ORANGE), 0, 0, 0),
    }
    for side = -1, 1, 2 do
        table.insert(simple, add(self.skate, gadget(Vector3.new(1.1, 0.12, 0.75), ORANGE), 0, 0.13, side * 1.72, CFrame.Angles(-side * 0.4, 0, 0)))
    end
    task.spawn(function()
        local deck, offset = Human.meshPart(Body.buildDeck(ORANGE, VIOLET), 1)
        if deck then
            deck.Anchored = true
            deck.CanCollide, deck.CanTouch, deck.CanQuery = false, false, false
            deck.Reflectance = 0.03
            for i = #self.skate, 1, -1 do
                if table.find(simple, self.skate[i].part) then
                    self.skate[i].part:Destroy()
                    table.remove(self.skate, i)
                end
            end
            table.insert(self.skate, { part = deck, offset = offset })
        end
    end)
    -- lumiere sous la planche
    local glow = add(self.skate, gadget(Vector3.new(0.5, 0.05, 1.5), VIOLET, Enum.Material.Neon), 0, -0.1, 0)
    local light = Instance.new("PointLight")
    light.Color, light.Range, light.Brightness = VIOLET, 9, 3
    light.Parent = glow
    for side = -1, 1, 2 do
        -- essieu et roues lumineuses
        add(self.skate, gadget(Vector3.new(0.4, 0.14, 0.5), steel, Enum.Material.Metal), 0, -0.13, side * 1.12)
        local axle = add(self.skate, gadget(Vector3.new(1.05, 0.13, 0.13), steel, Enum.Material.Metal), 0, -0.26, side * 1.12)
        axle.Shape = Enum.PartType.Cylinder
        for wheel = -1, 1, 2 do
            local tire = add(self.skate, gadget(Vector3.new(0.3, 0.5, 0.5), ORANGE, Enum.Material.Neon), wheel * 0.44, -0.28, side * 1.12)
            tire.Shape = Enum.PartType.Cylinder
            local hub = add(self.skate, gadget(Vector3.new(0.33, 0.24, 0.24), C(240, 240, 244), Enum.Material.Metal), wheel * 0.44, -0.28, side * 1.12)
            hub.Shape = Enum.PartType.Cylinder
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

    -- trainees lumineuses derriere la planche
    for side = -1, 1, 2 do
        local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
        top.Position, bottom.Position = Vector3.new(side * 0.22, 0, 0.7), Vector3.new(side * 0.3, 0, 0.7)
        top.Parent, bottom.Parent = glow, glow
        local trail = Instance.new("Trail")
        trail.Attachment0, trail.Attachment1 = top, bottom
        trail.Color = ColorSequence.new(ORANGE, VIOLET)
        trail.Transparency = NumberSequence.new(0.2, 1)
        trail.LightEmission, trail.Lifetime, trail.MaxLength = 1, 0.35, 16
        trail.FaceCamera = true
        trail.Parent = glow
    end

    -- etincelles des pieces, poussiere a l'atterrissage
    self.fx = gadget(Vector3.one, ORANGE)
    self.fx.Transparency = 1
    self.fx.Parent = parent
    local function emitter(texture, color, size, speed, emission)
        local e = Instance.new("ParticleEmitter")
        e.Enabled = false
        e.Texture = texture
        e.Color = ColorSequence.new(color)
        e.Size = NumberSequence.new(size, 0)
        e.Transparency = NumberSequence.new(0.2, 1)
        e.Lifetime = NumberRange.new(0.25, 0.5)
        e.Speed = NumberRange.new(speed * 0.5, speed)
        e.SpreadAngle = Vector2.new(180, 180)
        e.LightEmission = emission
        e.LockedToPart = true -- suit le joueur, qui va vite
        e.Parent = self.fx
        return e
    end
    self.sparks = emitter("rbxasset://textures/particles/sparkles_main.dds", C(255, 205, 80), 0.7, 9, 1)
    self.dust = emitter("rbxasset://textures/particles/smoke_main.dds", C(170, 160, 150), 1.8, 6, 0)
    return self
end

function Runner:effect(kind)
    if kind == "coin" then
        self.sparks:Emit(30)
    elseif kind == "land" then
        self.dust:Emit(8)
    end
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
            target, rate = if boarding then POSES.crouch else POSES.slide, 22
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

    local lift = if boarding then 0.62 else 0
    self.fx.CFrame = CFrame.new(sim.x, sim.y + (if sim.grounded then 0.8 else 2), worldZ)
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
    elseif sim.roll > 0 and sim.grounded and not boarding then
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
    show(self.skate, boarding, CFrame.new(sim.x, sim.y + 0.54, worldZ) * CFrame.Angles(0, -self.lean * 1.6, -self.lean * 1.2))
    show(self.jet, flying, human.bones.spine and human.bones.spine * CFrame.new(0, 0.65, -0.2))
end

return Runner
