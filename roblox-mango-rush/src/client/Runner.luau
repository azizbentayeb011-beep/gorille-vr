--[[
    COIN RUNNER - le coureur
    Un humain (voir Human), son skate et son jetpack, selon l'etat de la course.
]]
local Human = require(script.Parent:WaitForChild("Human"))
local Body = require(script.Parent:WaitForChild("Body"))
local Moves = require(script.Parent:WaitForChild("Moves"))
local Looks = require(script.Parent:WaitForChild("Looks"))
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("CoinRunner"):WaitForChild("Config"))

local Runner = {}
Runner.__index = Runner

local C = Color3.fromRGB
local ORANGE, VIOLET = C(255, 106, 32), C(150, 60, 255) -- skate
local LOOK = Looks.skins.ninja

local K = LOOK.scale / 0.88 -- le skate et le jetpack suivent la taille du perso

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
    self.moves = Moves.new()
    self.human = Human.new(LOOK, parent)
    self.skin, self.capeId = "ninja", ""

    -- skate : planche, grip, bouts releves, roues
    local wood, grip, steel = Color3.fromRGB(150, 104, 62), Color3.fromRGB(30, 30, 32), Color3.fromRGB(150, 154, 160)
    self.skate, self.jet = {}, {}
    local function add(list, p, x, y, z, angles)
        p.Size *= K
        table.insert(list, { part = p, offset = CFrame.new(x * K, y * K, z * K) * (angles or CFrame.new()) })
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
        local deck, offset = Human.meshPart(Body.buildDeck(ORANGE, VIOLET), K)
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

-- Habille le coureur : identifiants de la boutique (cape "" = aucune)
function Runner:wear(skin, cape)
    if skin ~= self.skin then
        self.skin = skin
        self.human:setLook(Looks.skins[skin] or LOOK)
    end
    if cape ~= self.capeId then
        self.capeId = cape
        self.human:setCape(Looks.capes[cape])
        self.human.gust = 1 -- un coup de vent pour la montrer
    end
end

-- Etiquette doree au-dessus de la tete, seulement pour le createur du jeu
function Runner:setCreator(on)
    if on and not self.tag then
        local anchor = gadget(Vector3.one * 0.1, ORANGE)
        anchor.Transparency = 1
        anchor.Parent = self.parent
        local gui = Instance.new("BillboardGui")
        gui.Name = "Creator"
        gui.Size = UDim2.fromScale(4.4, 1.3)
        gui.LightInfluence = 0
        gui.Adornee = anchor
        -- facon dessin anime : ombre noire epaisse, gros contour, degrade jaune-orange
        local function text(content, size, pos, color, turn)
            local t = Instance.new("TextLabel")
            t.Size, t.Position, t.Rotation = size, pos, turn
            t.BackgroundTransparency = 1
            t.Font = Enum.Font.LuckiestGuy
            t.TextScaled = true
            t.Text, t.TextColor3 = content, color
            local line = Instance.new("UIStroke")
            line.Thickness, line.Color = 4, C(14, 10, 20)
            line.Parent = t
            t.Parent = gui
            return t
        end
        text("Creator", UDim2.fromScale(0.72, 0.8), UDim2.fromScale(0.26, 0.17), C(14, 10, 20), -3)
        local front = text("Creator", UDim2.fromScale(0.72, 0.8), UDim2.fromScale(0.26, 0.1), C(255, 255, 255), -3)
        local fade = Instance.new("UIGradient")
        fade.Color = ColorSequence.new(C(255, 236, 70), C(255, 110, 44))
        fade.Rotation = 90
        fade.Parent = front
        text("👑", UDim2.fromScale(0.28, 0.9), UDim2.fromScale(0, 0.03), C(255, 255, 255), -12)
        gui.Parent = anchor
        self.tag = anchor
    elseif not on and self.tag then
        self.tag:Destroy()
        self.tag = nil
    end
end

-- mode : "menu", "run", "pause", "over"
function Runner:update(dt, sim, worldZ, mode, yaw)
    local human, moves = self.human, self.moves
    local flying = sim.powers.jet > 0
    local boarding = sim.board > 0 and not flying
    if mode ~= "pause" then
        moves:update(human, dt, sim, mode, Config.GRAVITY)
    end

    local lift = if boarding then 0.62 * K else 0
    self.fx.CFrame = CFrame.new(sim.viewX, sim.viewY + (if sim.grounded then 0.8 else 2), worldZ)
    local base = CFrame.new(sim.viewX, sim.viewY + lift, worldZ) * CFrame.Angles(0, -moves.lean, -moves.lean * 0.6)
    yaw = yaw or (if mode == "menu" then math.pi else 0)
    if yaw ~= 0 then
        base *= CFrame.Angles(0, yaw, 0)
    end
    -- hauteur du bassin imposee quand les pieds ne touchent pas le sol
    local fixed = nil
    if flying then
        fixed = 2.6
    elseif sim.dead and mode ~= "menu" then
        fixed = math.max(0.42, 2.7 - (self.fallen or 0) * 7)
        self.fallen = (self.fallen or 0) + (if mode == "pause" then 0 else dt)
    elseif sim.roll > 0 and sim.grounded and not boarding then
        fixed = 0.58
    end
    if not sim.dead then
        self.fallen = 0
    end
    if mode ~= "pause" then
        local speed = if mode == "menu" then 0.1 elseif sim.dead then 0 else math.clamp(sim.speed / 95, 0.3, 1)
        human:updateCape(dt, speed, if sim.grounded or sim.dead then 0 else sim.vy, sim.viewX)
    end
    human:hideCape(flying) -- le jetpack prend sa place
    human:place(base * moves:spinBody(LOOK.scale), fixed, moves.float)

    if self.tag and human.bones.head then
        self.tag.CFrame = CFrame.new(human.bones.head.Position + Vector3.new(0, 1.55 + math.sin(os.clock() * 3) * 0.07, 0))
    end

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
    show(self.skate, boarding, CFrame.new(sim.viewX, sim.viewY + 0.54 * K, worldZ) * CFrame.Angles(0, -moves.lean * 1.6, -moves.lean * 1.2) * moves:spinBoard())
    show(self.jet, flying, human.bones.spine and human.bones.spine * CFrame.new(0, 0.65 * K, -0.2 * K))
end

return Runner
