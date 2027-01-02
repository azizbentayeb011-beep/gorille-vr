--[[
    COIN RUNNER - effets du skin Lumineux
    Lumiere autour du corps, flocons blancs et turquoise, ruban de lumiere derriere lui.
]]
local Human = require(script.Parent:WaitForChild("Human"))

local Aura = {}
Aura.__index = Aura

local C = Color3.fromRGB
local WHITE, CYAN = C(255, 255, 255), C(90, 240, 255)
local COUNT, LIFE = 26, 1.3
local rng = Random.new()

-- Un flocon : trois branches, chacune avec ses petites pointes (liste de { cadre, longueur })
local function bars()
    local list = {}
    for i = 0, 5 do
        local arm = CFrame.Angles(0, 0, i * math.pi / 3)
        table.insert(list, { arm * CFrame.new(0, 0.25, 0), 0.5 })
        for side = -1, 1, 2 do
            table.insert(list, { arm * CFrame.new(side * 0.075, 0.37, 0) * CFrame.Angles(0, 0, -side * 0.8), 0.2 })
        end
    end
    return list
end

local function flakeMesh()
    local piece = { verts = {}, normals = {}, colors = {}, tris = {}, material = Enum.Material.Neon }
    for _, bar in bars() do
        local cf, h = bar[1], bar[2] / 2
        for face = -1, 1, 2 do
            local first = #piece.verts
            for _, p in { { -0.035, -h }, { 0.035, -h }, { 0.035, h }, { -0.035, h } } do
                table.insert(piece.verts, cf * Vector3.new(p[1], p[2], face * 0.02))
                table.insert(piece.normals, Vector3.new(0, 0, face))
                table.insert(piece.colors, WHITE)
            end
            for _, t in if face > 0 then { { 1, 2, 3 }, { 1, 3, 4 } } else { { 3, 2, 1 }, { 4, 3, 1 } } do
                table.insert(piece.tris, { first + t[1], first + t[2], first + t[3] })
            end
        end
    end
    return piece
end

local function quiet(p)
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
    return p
end

function Aura.new(parent)
    local self = setmetatable({}, Aura)
    self.folder = Instance.new("Folder")
    self.folder.Name = "Aura"
    self.folder.Parent = parent
    self.flakes, self.wait = {}, 0

    -- ruban de lumiere et lampe, portes par un point invisible
    local p = quiet(Instance.new("Part"))
    p.Size, p.Transparency = Vector3.one * 0.1, 1
    self.holder = p
    local left, right = Instance.new("Attachment"), Instance.new("Attachment")
    left.Position, right.Position = Vector3.new(-0.38, 0, 0), Vector3.new(0.38, 0, 0)
    left.Parent, right.Parent = p, p
    local trail = Instance.new("Trail")
    trail.Attachment0, trail.Attachment1 = left, right
    trail.Color = ColorSequence.new(C(190, 236, 255))
    trail.Transparency = NumberSequence.new(0.35, 1)
    trail.LightEmission, trail.LightInfluence = 0.6, 0
    trail.Lifetime = 0.45
    trail.Parent = p
    self.trail = trail
    local lamp = Instance.new("PointLight")
    lamp.Color, lamp.Range, lamp.Brightness = C(226, 246, 255), 16, 2.2
    lamp.Parent = p
    p.Parent = self.folder

    -- lisere blanc tout autour du corps : avec le Bloom du jeu, il fait le halo
    local glow = Instance.new("Highlight")
    glow.FillColor, glow.FillTransparency = WHITE, 0.55
    glow.OutlineColor, glow.OutlineTransparency = WHITE, 0
    glow.DepthMode = Enum.HighlightDepthMode.Occluded
    self.glow = glow

    task.spawn(function()
        local ok, mesh = pcall(Human.meshPart, flakeMesh(), 1)
        for i = 1, COUNT do
            local f
            if ok and mesh then
                f = mesh:Clone()
            else -- si Roblox refuse les maillages : de petits eclats
                f = Instance.new("Part")
                f.Size, f.Material = Vector3.new(0.5, 0.5, 0.05), Enum.Material.Neon
            end
            quiet(f)
            f.Color = if i % 2 == 0 then CYAN else WHITE
            self.flakes[i] = { part = f, life = 0 }
        end
    end)
    return self
end

-- body : dossier du personnage ; at : sa position ; z : distance parcourue ; speed : sa vitesse ; running : en course
function Aura:update(dt, body, at, z, speed, running)
    self.glow.Parent = body
    self.trail.Enabled = running
    if self.last and math.abs(at.Z - self.last) > 400 then
        self.trail:Clear() -- le monde vient d'etre ramene vers 0
    end
    self.last = at.Z
    self.holder.CFrame = CFrame.new(at + Vector3.new(0, 1.5, 0.5))
    self.wait -= dt
    for _, f in self.flakes do
        if f.life <= 0 and self.wait <= 0 then
            self.wait = if running then 0.05 else 0.16
            f.life = LIFE
            f.z = z + (if running then rng:NextNumber(0, 4) else rng:NextNumber(-2, 2))
            f.x, f.y = at.X + rng:NextNumber(-2.2, 2.2), at.Y + rng:NextNumber(0.4, 4.2)
            f.vx, f.vy, f.vz = rng:NextNumber(-3, 3), rng:NextNumber(-1, 3), speed * rng:NextNumber(0.55, 0.9)
            f.turn = Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-5, 5), rng:NextNumber(-4, 4))
            f.spin = rng:NextNumber(0, 6)
            f.size = rng:NextNumber(0.6, 1.1)
            f.base = f.base or f.part.Size
            f.part.Size = f.base * f.size
            f.part.Parent = self.folder
        end
        if f.life > 0 then
            f.life -= dt
            f.spin += dt
            f.x, f.y, f.z = f.x + f.vx * dt, f.y + f.vy * dt, f.z + f.vz * dt
            f.part.CFrame = CFrame.new(f.x, f.y, at.Z + z - f.z) * CFrame.Angles(f.turn.X * f.spin, f.turn.Y * f.spin, f.turn.Z * f.spin)
            f.part.Transparency = math.clamp(1 - f.life / LIFE * 1.6, 0, 1)
            if f.life <= 0 then
                f.part.Parent = nil
            end
        end
    end
end

function Aura:destroy()
    self.glow:Destroy()
    self.folder:Destroy()
    for _, f in self.flakes do
        f.part:Destroy()
    end
end

return Aura
