--[[
    COIN RUNNER - le coureur
    Un humain (voir Human) et son skate, selon l'etat de la course.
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

local K = LOOK.scale / 0.88 -- le skate suit la taille du perso

local WHEEL = 0.3 -- rayon des roues
local DECK = 0.37 + WHEEL -- hauteur de la planche quand les roues touchent le sol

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
    self.skate = {}
    local function add(list, p, x, y, z, angles)
        p.Size *= K
        table.insert(list, { part = p, offset = CFrame.new(x * K, y * K, z * K) * (angles or CFrame.new()) })
        return p
    end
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
    -- cachee dans la planche : porte les trainees
    local core = add(self.skate, gadget(Vector3.new(0.5, 0.05, 1.5), grip), 0, 0, 0)
    for side = -1, 1, 2 do
        -- essieu et grosses roues claires, qui depassent de la planche
        add(self.skate, gadget(Vector3.new(0.42, 0.3, 0.5), steel, Enum.Material.Metal), 0, -0.2, side * 1.12)
        local axle = add(self.skate, gadget(Vector3.new(1.3, 0.15, 0.15), steel, Enum.Material.Metal), 0, -0.37, side * 1.12)
        axle.Shape = Enum.PartType.Cylinder
        for wheel = -1, 1, 2 do
            for _, w in { { 0.32, WHEEL * 2, C(246, 240, 224) }, { 0.35, 0.32, ORANGE }, { 0.38, 0.13, steel } } do -- pneu, jante, ecrou
                local disc = add(self.skate, gadget(Vector3.new(w[1], w[2], w[2]), w[3]), wheel * 0.58, -0.37, side * 1.12)
                disc.Shape = Enum.PartType.Cylinder
            end
        end
    end

    -- trainees lumineuses derriere la planche
    for side = -1, 1, 2 do
        local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
        top.Position, bottom.Position = Vector3.new(side * 0.22, 0, 0.7), Vector3.new(side * 0.3, 0, 0.7)
        top.Parent, bottom.Parent = core, core
        local trail = Instance.new("Trail")
        trail.Attachment0, trail.Attachment1 = top, bottom
        trail.Color = ColorSequence.new(ORANGE, VIOLET)
        trail.Transparency = NumberSequence.new(0.2, 1)
        trail.LightEmission, trail.Lifetime, trail.MaxLength = 1, 0.35, 16
        trail.FaceCamera = true
        trail.Parent = core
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
    elseif kind == "lava" then
        self.sparks:Emit(45)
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

-- Etiquette au-dessus de la tete : "Creator" (createur du jeu), "Content Creator" (cape CC) ou rien
function Runner:setTag(kind)
    if kind == self.tagKind then
        return
    end
    self.tagKind = kind
    if self.tag then
        self.tag:Destroy()
        self.tag = nil
    end
    if kind then
        local anchor = gadget(Vector3.one * 0.1, ORANGE)
        anchor.Transparency = 1
        anchor.Parent = self.parent
        local gui = Instance.new("BillboardGui")
        gui.Name = kind
        local cc = kind == "Content Creator" -- en vert, plus long et bien droit
        local turn = if cc then 0 else -3
        self.tagGui, self.tagWide, self.tagHigh = gui, if cc then 7.6 else 4.4, if cc then 1.5 else 1.3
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
        local size, x = UDim2.fromScale(if cc then 0.8 else 0.72, 0.8), if cc then 0.18 else 0.26
        text(kind, size, UDim2.fromScale(x, 0.17), C(14, 10, 20), turn)
        local front = text(kind, size, UDim2.fromScale(x, 0.1), C(255, 255, 255), turn)
        local fade = Instance.new("UIGradient")
        fade.Color = if cc then ColorSequence.new(C(150, 255, 120), C(24, 200, 60)) else ColorSequence.new(C(255, 236, 70), C(255, 110, 44))
        fade.Rotation = 90
        fade.Parent = front
        text("👑", UDim2.fromScale(if cc then 0.18 else 0.28, 0.9), UDim2.fromScale(0, 0.03), C(255, 255, 255), turn * 4)
        gui.Parent = anchor
        self.tag = anchor
    end
end

-- mode : "menu", "run", "pause", "over"
function Runner:update(dt, sim, worldZ, mode, yaw)
    local human, moves = self.human, self.moves
    local boarding = sim.board > 0
    if mode ~= "pause" then
        moves:update(human, dt, sim, mode, Config.GRAVITY)
    end

    -- sur le skate, tout suit la pente du sol
    local sunk = if sim.deathReason == "lava" then math.min(4, (self.fallen or 0) * 5) else 0 -- il s'enfonce dans la lave
    local ground = CFrame.new(sim.viewX, sim.viewY - sunk, worldZ) * CFrame.Angles(if boarding then moves.slope else 0, 0, 0)
    local lift = if boarding then (DECK + 0.08) * K else 0
    self.fx.CFrame = CFrame.new(sim.viewX, sim.viewY + (if sim.grounded then 0.8 else 2), worldZ)
    local base = ground * CFrame.new(0, lift, 0) * CFrame.Angles(0, -moves.lean, -moves.lean * 0.6)
    yaw = yaw or (if mode == "menu" then math.pi else 0)
    if yaw ~= 0 then
        base *= CFrame.Angles(0, yaw, 0)
    end
    -- hauteur du bassin imposee quand les pieds ne touchent pas le sol
    local fixed = nil
    if sim.dead and mode ~= "menu" then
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
    human:place(base * moves:spinBody(LOOK.scale), fixed, moves.float)

    if self.tag and human.bones.head then
        local small = if mode == "menu" then 0.55 else 1 -- a l'accueil : petit, sous le titre
        self.tagGui.Size = UDim2.fromScale(self.tagWide * small, self.tagHigh * small)
        self.tag.CFrame = CFrame.new(human.bones.head.Position + Vector3.new(0, 0.4 + 1.15 * small + math.sin(os.clock() * 3) * 0.07, 0))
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
    local board = ground * CFrame.new(0, DECK * K, 0) * CFrame.Angles(0, -moves.lean * 1.6, -moves.lean * 1.5 * moves.float) * moves:spinBoard()
    local posing = mode == "menu" and moves.posing and human.bones.footR
    if posing then -- accueil : la planche est sous son pied
        local foot = human.bones.footR.Position
        board = CFrame.new(foot.X, sim.viewY + DECK * K, foot.Z) * CFrame.Angles(0, 1.2, 0)
    end
    show(self.skate, boarding or posing, board)
end

return Runner
