--[[
    COIN RUNNER - decor de l'accueil
    Une ville la nuit : le coureur attend sur le toit d'un train (hauteur 0), un
    autre train a cote, des guirlandes, l'eau, et COIN RUNNER ecrit dans le ciel.
    Le site utilise la meme scene, exportee depuis ce fichier.
]]
local Human = require(script.Parent:WaitForChild("Human"))

local Lobby = {}
Lobby.__index = Lobby

local C, M = Color3.fromRGB, Enum.Material
local V = Vector3.new
local WARM = C(255, 220, 140)
local WATER, DECK = -19, -11
local EYE = V(0, 4.6, 15) -- d'ou on regarde : sert a placer les reflets sur l'eau
local CONFETTI, BURSTS = 36, { C(255, 196, 70), C(70, 200, 255), C(255, 90, 180), C(170, 110, 255), C(120, 255, 170) }

-- Dans Roblox, le Neon brille bien plus que sa couleur : on l'assombrit (le site exporte avec 1)
Lobby.GLOW = 0.5
local function dim(color)
    return C(0, 0, 0):Lerp(color, Lobby.GLOW)
end

local function part(parent, size, cf, color, material, shape)
    local p = Instance.new("Part")
    p.Anchored, p.CastShadow = true, false
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Size, p.Color, p.Material = size, color, material or M.SmoothPlastic
    if material == M.Neon and math.max(color.R, color.G, color.B) > 0.3 then -- l'eau, deja sombre, ne change pas
        p.Color = dim(color)
    end
    if shape then
        p.Shape = shape
    end
    p.CFrame = cf
    p.Parent = parent
    return p
end

local function at(x, y, z)
    return CFrame.new(x, y, z)
end

local function bulb(parent, p, size, color)
    return part(parent, V(size, size, size), CFrame.new(p), color or WARM, M.Neon, Enum.PartType.Ball)
end

local function rod(parent, a, b, thick, color, material)
    return part(parent, V(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, material)
end

-- Fenetres allumees : des milliers de petits carres dans quelques maillages
local function windows(color)
    return { verts = {}, normals = {}, colors = {}, tris = {}, material = M.Neon, color = color }
end
local function quad(mesh, a, b, c, d, normal, color)
    local n = #mesh.verts
    for _, p in { a, b, c, d } do
        table.insert(mesh.verts, p)
        table.insert(mesh.normals, normal)
        table.insert(mesh.colors, dim(color))
    end
    table.insert(mesh.tris, { n + 1, n + 2, n + 3 })
    table.insert(mesh.tris, { n + 1, n + 3, n + 4 })
end

local function skyline(m, rng)
    local tints = { windows(C(255, 206, 120)), windows(C(255, 158, 84)), windows(C(110, 200, 255)), windows(C(255, 120, 210)) }
    local function light(p, right, normal, wide, high)
        local r = rng:NextNumber()
        local mesh = tints[if r < 0.58 then 1 elseif r < 0.84 then 2 elseif r < 0.95 then 3 else 4]
        local x, y = right * wide / 2, V(0, high / 2, 0)
        quad(mesh, p - x - y, p + x - y, p + x + y, p - x + y, normal, mesh.color)
        if rng:NextNumber() < 0.5 then -- son reflet, etire sur l'eau
            local f = (EYE.Y - WATER) / (EYE.Y - WATER + p.Y - WATER)
            local q = EYE + (p - EYE) * f
            local w, long = wide * f / 2, 2.5 + 3 * rng:NextNumber()
            local low = WATER + 0.1
            local away = V(q.X - EYE.X, 0, q.Z - EYE.Z).Unit * long -- dans l'axe du regard
            local side = V(-away.Z, 0, away.X).Unit * w
            q = V(q.X, low, q.Z)
            quad(mesh, q - away - side, q - away + side, q + away + side, q + away - side, Vector3.yAxis, mesh.color:Lerp(C(20, 8, 60), 0.62))
        end
    end
    for row = 0, 1 do
        local x = -235
        while x < 235 do
            local w = 13 + rng:NextInteger(0, 9)
            local cx, far = x + w / 2, math.abs(x + w / 2) / 235
            local h = 17 + 9 * rng:NextNumber() + 92 * far ^ 1.3 * (0.55 + 0.6 * rng:NextNumber()) + row * 9
            local z = -212 - row * 26 + 12 * rng:NextNumber()
            local body = C(30 + rng:NextInteger(0, 12), 20 + rng:NextInteger(0, 8), 62 + rng:NextInteger(0, 18))
            part(m, V(w, h, 16), at(cx, WATER + h / 2, z - 8), body)
            for wy = 5, h - 3, 3.6 do
                for wx = 2, w - 2, 2.9 do
                    if rng:NextNumber() < 0.5 then
                        light(V(x + wx, WATER + wy, z + 0.1), Vector3.xAxis, Vector3.zAxis, 1.3, 1.7)
                    end
                end
            end
            if far > 0.35 and row == 0 then -- le cote qu'on voit
                local s = if cx > 0 then -1 else 1
                for wy = 5, h - 3, 3.6 do
                    for d = 2, 14, 3 do
                        if rng:NextNumber() < 0.45 then
                            light(V(cx + s * (w / 2 + 0.1), WATER + wy, z - d), V(0, 0, -s), V(s, 0, 0), 1.3, 1.7)
                        end
                    end
                end
            end
            if rng:NextNumber() < 0.42 then -- neon sur le toit ou le long du mur
                local glow = ({ C(255, 60, 170), C(60, 210, 255), C(160, 80, 255), C(255, 170, 60) })[rng:NextInteger(1, 4)]
                if rng:NextNumber() < 0.6 then
                    part(m, V(w + 0.6, 0.8, 0.8), at(cx, WATER + h, z + 0.4), glow, M.Neon)
                else
                    for s = -1, 1, 2 do
                        part(m, V(0.7, h * 0.8, 0.7), at(cx + s * w / 2, WATER + h * 0.6, z + 0.3), glow, M.Neon)
                    end
                end
            end
            if h > 75 then
                rod(m, V(cx, WATER + h, z - 6), V(cx, WATER + h + 12, z - 6), 0.5, C(60, 50, 90))
                bulb(m, V(cx, WATER + h + 12, z - 6), 1.6, C(255, 60, 60))
            end
            x += w + 1
        end
    end
    for _, mesh in tints do
        local p, offset = Human.meshPart(mesh, 1)
        if p then -- si Roblox refuse les maillages, il reste les neons
            p.Anchored, p.CastShadow = true, false
            p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
            p.CFrame = offset -- la couleur est deja dans les sommets
            p.Parent = m
        end
    end
end

-- Lettres en traits, dans une case de 1 sur 1.45
local function arc(cx, cy, rx, ry, from, to)
    local list = {}
    for i = 0, 14 do
        local a = math.rad(from + (to - from) * i / 14)
        table.insert(list, { cx + rx * math.cos(a), cy + ry * math.sin(a) })
    end
    return list
end
local STAR = {}
for i = 0, 10 do
    local a, r = math.pi / 2 + i * math.pi / 5, if i % 2 == 0 then 0.3 else 0.13
    table.insert(STAR, { 0.5 + r * math.cos(a), 0.725 + r * math.sin(a) })
end
local LETTERS = {
    C = { arc(0.55, 0.725, 0.55, 0.725, 48, 312) },
    O = { arc(0.5, 0.725, 0.66, 0.725, 0, 360), STAR }, -- le O est une piece
    I = { { { 0.5, 0 }, { 0.5, 1.45 } } },
    N = { { { 0, 0 }, { 0, 1.45 }, { 1, 0 }, { 1, 1.45 } } },
    U = { { { 0, 1.45 }, { 0, 0.5 }, { 0.15, 0.14 }, { 0.5, 0 }, { 0.85, 0.14 }, { 1, 0.5 }, { 1, 1.45 } } },
    E = { { { 1, 1.45 }, { 0, 1.45 }, { 0, 0 }, { 1, 0 } }, { { 0, 0.75 }, { 0.8, 0.75 } } },
    R = { { { 0, 0 }, { 0, 1.45 }, { 0.6, 1.45 }, { 0.92, 1.3 }, { 1, 1.08 }, { 0.92, 0.84 }, { 0.6, 0.7 }, { 0, 0.7 } }, { { 0.5, 0.7 }, { 1, 0 } } },
}
local function sign(m, text, base)
    local size, gap, z = 11, 5.2, -228
    local x = -(#text * size + (#text - 1) * gap) / 2
    for letter in text:gmatch(".") do
        for _, line in LETTERS[letter] do
            for i = 1, #line - 1 do
                local a = V(x + line[i][1] * size, base + line[i][2] * size, z)
                local b = V(x + line[i + 1][1] * size, base + line[i + 1][2] * size, z)
                rod(m, a, b, 0.75, C(255, 214, 120), M.Neon)
                local count = math.max(1, math.floor((b - a).Magnitude / 2.4))
                for k = 0, count - 1 do
                    bulb(m, a:Lerp(b, k / count), 1.5, C(255, 226, 150))
                end
            end
        end
        x += size + gap
    end
end

-- train(cars, couleur) : le train du jeu (voir World)
function Lobby.new(train)
    local self = setmetatable({}, Lobby)
    local rng = Random.new(12)
    local m = Instance.new("Model")
    m.Name = "Accueil"
    self.model = m

    part(m, V(900, 1, 420), at(0, WATER - 0.5, -150), C(14, 9, 42), M.Neon) -- sans lumiere : elle reste sombre
    skyline(m, rng)
    sign(m, "COIN", 50)
    sign(m, "RUNNER", 29)
    -- quai au loin, avec sa rangee de lumieres
    part(m, V(520, 5, 6), at(0, WATER + 2.5, -206), C(40, 28, 74))
    for x = -230, 230, 9 do
        bulb(m, V(x, WATER + 6, -202), 1)
    end

    -- pont : deux voies, parapets, lampadaires et guirlandes
    local LEFT, RIGHT = -17, 9
    part(m, V(RIGHT - LEFT, 1.2, 226), at((LEFT + RIGHT) / 2, DECK - 0.6, -93), C(44, 40, 62), M.Concrete)
    for _, lane in { -9, 0 } do
        for s = -1, 1, 2 do
            part(m, V(0.35, 0.5, 226), at(lane + s * 2.5, DECK + 0.25, -93), C(120, 118, 140), M.Metal)
        end
    end
    for _, x in { LEFT, RIGHT } do
        part(m, V(1.2, 3, 226), at(x, DECK + 1.2, -93), C(92, 84, 122), M.Concrete)
        part(m, V(1.7, 0.5, 226), at(x, DECK + 2.9, -93), C(122, 112, 156), M.Concrete)
        local last
        for i = 0, 8 do
            local z = 6 - i * 24
            local top = V(x, 3.4, z)
            rod(m, V(x, DECK + 3, z), top, 0.45, C(18, 16, 26), M.Metal)
            part(m, V(1.1, 1.4, 1.1), at(x, DECK + 3.6, z), C(18, 16, 26), M.Metal)
            rod(m, top - V(2, 0.5, 0), top + V(2, -0.5, 0), 0.3, C(18, 16, 26), M.Metal)
            for s = -1, 1, 2 do
                local lamp = top + V(s * 2, -1.5, 0)
                part(m, V(0.9, 1.3, 0.9), CFrame.new(lamp), C(255, 232, 160), M.Neon)
                part(m, V(1.3, 0.25, 1.3), CFrame.new(lamp + V(0, 0.8, 0)), C(18, 16, 26), M.Metal)
                bulb(m, lamp, 1.05, C(255, 232, 160)) -- le halo, plus large que l'ampoule
            end
            if last then
                local from = last
                for k = 1, 8 do
                    local f = k / 9
                    bulb(m, from:Lerp(top, f) - V(0, 2.6 * 4 * f * (1 - f) + 0.2, 0), 0.34)
                end
            end
            last = top
        end
    end

    -- trains : le sien, violet, et un rouge a cote
    local function park(color, x, z, paint, glow)
        local t = train(4, color)
        for _, p in t:GetDescendants() do
            if p:IsA("SurfaceGui") then
                p:Destroy() -- pas d'inscriptions derriere le texte du menu
            elseif p:IsA("BasePart") then
                local r, g, b = math.round(p.Color.R * 255), math.round(p.Color.G * 255), math.round(p.Color.B * 255)
                p.Color = paint[`{r},{g},{b}`] or p.Color
                p.CFrame = at(x, DECK - 0.07, z) * p.CFrame
                p.CastShadow = false
            end
        end
        for s = -1, 1, 2 do
            part(m, V(0.2, 0.22, 158), at(x + s * 3.72, -1.25, z - 79.5), glow, M.Neon)
            part(m, V(0.35, 5.6, 0.35), at(x + s * 3.55, -3.9, z + 0.1), glow, M.Neon)
        end
        for _, y in { -1.1, -6.7 } do
            part(m, V(7.4, 0.35, 0.35), at(x, y, z + 0.1), glow, M.Neon)
        end
        t.Parent = m
    end
    park(1, 0, 3.2, {
        ["168,172,176"] = C(38, 26, 66), ["112,114,118"] = C(42, 34, 66), ["128,130,134"] = C(58, 44, 96), ["86,88,92"] = C(70, 56, 110),
        ["150,34,32"] = C(120, 50, 230), ["120,124,128"] = C(30, 22, 52), ["52,54,58"] = C(24, 18, 40), ["206,168,112"] = C(150, 90, 255),
    }, C(164, 84, 255))
    park(1, -9, -12, {
        ["168,172,176"] = C(186, 28, 30), ["112,114,118"] = C(40, 42, 50), ["128,130,134"] = C(58, 60, 70), ["86,88,92"] = C(74, 76, 86),
        ["150,34,32"] = C(226, 34, 34), ["120,124,128"] = C(220, 220, 226),
    }, C(255, 64, 56))

    -- ciel : du bleu nuit au rose, derriere la ville
    local sky = part(nil, V(1900, 620, 1), at(0, 260, -330), C(60, 20, 110))
    local gui = Instance.new("SurfaceGui")
    gui.Face, gui.LightInfluence = Enum.NormalId.Back, 0
    gui.SizingMode, gui.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(200, 600)
    local f = Instance.new("Frame")
    f.Size, f.BorderSizePixel, f.BackgroundColor3 = UDim2.fromScale(1, 1), 0, C(255, 255, 255)
    local g = Instance.new("UIGradient")
    g.Rotation = 90
    g.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, C(10, 8, 42)), ColorSequenceKeypoint.new(0.6, C(28, 16, 92)),
        ColorSequenceKeypoint.new(0.78, C(86, 28, 132)), ColorSequenceKeypoint.new(0.9, C(206, 56, 146)), ColorSequenceKeypoint.new(1, C(255, 120, 130)),
    })
    g.Parent = f
    f.Parent = gui
    gui.Parent = sky

    -- ce qui bouge n'est pas exporte vers le site, qui a le sien
    local live = Instance.new("Folder")
    live.Name = "Fete"
    self.live = live
    sky.Parent = live
    local lamp = part(live, V(0.2, 0.2, 0.2), at(3, 7, 9), WARM)
    lamp.Transparency = 1
    local key = Instance.new("PointLight")
    key.Color, key.Range, key.Brightness = C(255, 236, 220), 26, 1.6
    key.Parent = lamp
    self.confetti, self.frames = {}, {}
    for i = 1, CONFETTI do
        self.confetti[i] = part(live, V(0.2, 0.02, 0.13), at(0, -100, 0), BURSTS[i % #BURSTS + 1], M.Neon)
    end
    self.rockets, self.nextRocket = {}, 0
    for i, color in BURSTS do
        local holder = part(live, V(1, 1, 1), at(0, -100, 0), color)
        holder.Transparency = 1
        local e = Instance.new("ParticleEmitter")
        e.Enabled = false
        e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        e.Color = ColorSequence.new(C(255, 250, 230), color)
        e.Size, e.Transparency = NumberSequence.new(3.2, 0.6), NumberSequence.new(0, 1)
        e.Lifetime, e.Speed = NumberRange.new(1.4, 2.1), NumberRange.new(26, 31)
        e.SpreadAngle, e.Drag, e.Acceleration = Vector2.new(180, 180), 1.4, V(0, -7, 0)
        e.LightEmission = 1
        e.Parent = holder
        self.rockets[i] = { holder = holder, emitter = e }
    end
    return self
end

function Lobby:show(parent)
    self.model.Parent, self.live.Parent = parent, parent
end

-- Confettis et feux d'artifice
function Lobby:update(now)
    for i = 1, CONFETTI do
        local a, t = i * 2.4, (now * (0.05 + i % 5 * 0.012) + i * 0.137) % 1
        self.frames[i] = at(math.sin(a * 1.7) * 11 + math.sin(now + a), 10 - 13 * t, math.cos(a) * 9 - 3) * CFrame.Angles(now * 2 + a, now * 1.3 + a, 0)
    end
    workspace:BulkMoveTo(self.confetti, self.frames, Enum.BulkMoveMode.FireCFrameChanged)
    if now > self.nextRocket then
        self.nextRocket = now + 0.75
        local n = math.floor(now / 0.75)
        local r = self.rockets[n % #self.rockets + 1]
        local side = if n % 2 == 0 then 1 else -1
        r.holder.CFrame = at(side * (70 + n * 37 % 70), 62 + n * 23 % 40, -240)
        r.emitter:Emit(70)
    end
end

return Lobby
