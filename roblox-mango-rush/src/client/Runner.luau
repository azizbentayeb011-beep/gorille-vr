--[[
    COIN RUNNER - le coureur
    Un humain (voir Human), selon l'etat de la course.
]]
local Human = require(script.Parent:WaitForChild("Human"))
local Body = require(script.Parent:WaitForChild("Body"))
local Moves = require(script.Parent:WaitForChild("Moves"))
local Looks = require(script.Parent:WaitForChild("Looks"))
local Aura = require(script.Parent:WaitForChild("Aura"))
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("CoinRunner"):WaitForChild("Config"))

local Runner = {}
Runner.__index = Runner

local C = Color3.fromRGB
local LOOK = Looks.skins.ninja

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

    -- etincelles des pieces, poussiere a l'atterrissage
    self.fx = gadget(Vector3.one, C(255, 255, 255))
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
    local look = Looks.skins[skin] or LOOK
    if cape == "" and look.cape then
        cape = look.cape -- ce skin a sa propre cape
    end
    if skin ~= self.skin then
        self.skin = skin
        self.human:setLook(look)
        if self.aura then
            self.aura:destroy()
        end
        self.aura = if look.aura then Aura.new(self.parent) else nil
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
        local anchor = gadget(Vector3.one * 0.1, C(255, 255, 255))
        anchor.Transparency = 1
        anchor.Parent = self.parent
        local gui = Instance.new("BillboardGui")
        gui.Name = kind
        local cc = kind == "Content Creator" -- en vert, plus long et bien droit
        local turn = if cc then 0 else -3
        self.tagGui, self.tagWide, self.tagHigh = gui, if cc then 7.6 else 5.2, if cc then 1.5 else 1.55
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
    if mode ~= "pause" then
        moves:update(human, dt, sim, mode, Config.GRAVITY)
    end

    local sunk = if sim.deathReason == "lava" then math.min(4, (self.fallen or 0) * 5) else 0 -- il s'enfonce dans la lave
    local ground = CFrame.new(sim.viewX, sim.viewY - sunk, worldZ)
    self.fx.CFrame = CFrame.new(sim.viewX, sim.viewY + (if sim.grounded then 0.8 else 2), worldZ)
    local base = ground * CFrame.Angles(0, -moves.lean, -moves.lean * 0.6)
    yaw = yaw or (if mode == "menu" then math.pi else 0)
    if yaw ~= 0 then
        base *= CFrame.Angles(0, yaw, 0)
    end
    -- hauteur du bassin imposee quand les pieds ne touchent pas le sol
    local fixed = nil
    if sim.dead and mode ~= "menu" then
        fixed = math.max(0.42, 2.2 - (self.fallen or 0) * 7)
        self.fallen = (self.fallen or 0) + (if mode == "pause" then 0 else dt)
    elseif sim.roll > 0 and sim.grounded then
        fixed = 1
    end
    if not sim.dead then
        self.fallen = 0
    end
    if mode ~= "pause" then
        local speed = if mode == "menu" then 0.1 elseif sim.dead then 0 else math.clamp(sim.speed / 95, 0.3, 1)
        human:updateCape(dt, speed, if sim.grounded or sim.dead then 0 else sim.vy, sim.viewX)
    end
    human:place(base * moves:spinBody(LOOK.scale), fixed, moves.float)
    if self.aura and mode ~= "pause" then
        self.aura:update(dt, human.folder, ground.Position, sim.viewZ, if mode == "menu" or sim.dead then 0 else sim.speed, mode == "run" and not sim.dead)
    end

    if self.tag and human.bones.head then
        local small = if mode == "menu" then 0.58 else 1 -- a l'accueil : petit, sous le titre
        self.tagGui.Enabled = not self.hideTag
        self.tagGui.Size = UDim2.fromScale(self.tagWide * small, self.tagHigh * small)
        self.tag.CFrame = CFrame.new(human.bones.head.Position + Vector3.new(0, 1.3 + (0.5 + self.tagHigh * 0.5) * small + math.sin(os.clock() * 3) * 0.07, 0))
    end

end

return Runner
