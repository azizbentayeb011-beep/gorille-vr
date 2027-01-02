--[[
    COIN RUNNER - decor et objets 3D
    Tout est construit avec des Parts et reutilise au lieu d'etre recree.
    La distance z de la logique devient -Z dans Roblox.
]]
local Lighting = game:GetService("Lighting")
local Human = require(script.Parent:WaitForChild("Human"))
local Body = require(script.Parent:WaitForChild("Body"))
local Textures = require(script.Parent:WaitForChild("Textures"))

local World = {}
World.__index = World

local CHUNK = 120
local CHUNKS = 6
local REBASE = 4000 -- on ramene le monde vers 0 pour garder des positions precises
local C = Color3.fromRGB
local M = Enum.Material
local coinModel -- la belle piece, nil si Roblox refuse les maillages
local GOLD = C(248, 178, 36)
local TRAIN_COLORS = { C(150, 34, 32), C(26, 68, 124), C(30, 96, 66), C(206, 120, 24) }
local POWER_COLORS = { repel = C(200, 40, 40), sneakers = C(40, 160, 80), slow = C(50, 105, 220), jet = C(150, 70, 210) }
-- facades : couleur + matiere
local FACADES = {
    { C(134, 74, 58), M.Brick },
    { C(112, 62, 50), M.Brick },
    { C(168, 128, 98), M.Brick },
    { C(196, 184, 162), M.Limestone },
    { C(176, 172, 164), M.Concrete },
    { C(204, 176, 138), M.Plaster },
    { C(150, 158, 160), M.Plaster },
}
local AWNINGS = { C(112, 30, 32), C(28, 66, 52), C(34, 48, 78), C(150, 116, 60) }
local CARS = { C(28, 30, 34), C(188, 192, 196), C(120, 24, 26), C(38, 62, 98), C(226, 226, 222) }
local STEEL, DARK, RUST = C(150, 154, 160), C(38, 40, 44), C(108, 70, 50)

-- declare avant World.new, qui le remplit
local images = {} -- salissures calculees au lancement (voir Textures)

local function part(parent, size, cf, color, material, shape)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Size = size
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    if shape then
        p.Shape = shape
    end
    p.CFrame = cf
    p.Parent = parent
    return p
end

-- petit element : pas d'ombre, pour rester fluide
local function detail(...)
    local p = part(...)
    p.CastShadow = false
    return p
end

-- finition : absente sur telephone (voir World.new)
local lite = false
local function fine(...)
    if not lite then
        detail(...)
    end
end

-- cylindre vertical (ou oriente par cf)
local function cylinder(parent, diameter, length, cf, color, material)
    return part(parent, Vector3.new(length, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, material, Enum.PartType.Cylinder)
end

local function wedge(parent, size, cf, color, material)
    local w = Instance.new("WedgePart")
    w.Anchored = true
    w.CanCollide, w.CanTouch, w.CanQuery = false, false, false
    w.Size, w.Color, w.Material = size, color, material
    w.CFrame = cf
    w.Parent = parent
    return w
end

local function at(x, y, z)
    return CFrame.new(x, y, z)
end

local function model(build)
    local m = Instance.new("Model")
    m.WorldPivot = CFrame.new()
    build(m)
    return m
end

-- Piece d'or a etoile (voir Body.buildCoin), copiee pour chaque piece de la piste
local function makeCoin()
    local gold, star = Body.buildCoin()
    local p = Human.meshPart(gold, 1)
    local mark, middle = nil, nil
    if p then
        mark, middle = Human.meshPart(star, 1)
    end
    if mark then
        mark.CFrame = p.CFrame * middle
        p.Reflectance = 0.15
        mark.Parent = p
        for _, piece in { p, mark } do
            piece.Anchored = true
            piece.CanCollide, piece.CanTouch, piece.CanQuery = false, false, false
        end
        mark.CastShadow = false
        coinModel = p
    end
end

-- isLite : decor allege pour les telephones
function World.new(config, sim, isLite)
    lite = isLite
    local self = setmetatable({}, World)
    self.cfg, self.sim = config, sim
    self.origin = 0
    self.views, self.pools = {}, {}
    self.folder = Instance.new("Folder")
    self.folder.Name = "CoinWorld"
    self.folder.Parent = workspace
    self:setupLighting()
    images = Textures.load()
    makeCoin()
    self.chunks = {}
    for i = 1, CHUNKS do
        local m = self:buildChunk(i)
        m.Parent = self.folder
        self.chunks[i] = { model = m }
    end
    self:buildGuard()
    return self
end

function World:setupLighting()
    Lighting.ClockTime = 16.3 -- lumiere doree de fin d'apres-midi
    Lighting.GeographicLatitude = 38
    Lighting.Brightness = 3
    Lighting.Ambient = C(112, 102, 122)
    Lighting.OutdoorAmbient = C(176, 160, 176)
    Lighting.EnvironmentDiffuseScale = 1
    Lighting.EnvironmentSpecularScale = 1
    Lighting.ShadowSoftness = 0.15
    Lighting.GlobalShadows = true
    local function effect(class, props, parent)
        local e = Instance.new(class)
        for key, value in props do
            e[key] = value
        end
        e.Parent = parent or Lighting
    end
    effect("Atmosphere", { Density = 0.34, Offset = 0.15, Color = C(255, 196, 160), Decay = C(200, 104, 120), Glare = 0.5, Haze = 2 })
    effect("BloomEffect", { Intensity = 0.7, Size = 30, Threshold = 1.3 })
    effect("SunRaysEffect", { Intensity = 0.07, Spread = 0.7 })
    effect("ColorCorrectionEffect", { Contrast = 0.16, Saturation = 0.14, TintColor = C(255, 244, 238) })
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        effect("Clouds", { Cover = 0.55, Density = 0.6, Color = C(255, 200, 180) }, terrain)
    end
end

-- ===== Textures et inscriptions =====
local function grime(p, faces, name, color, transparency, studs)
    for _, face in faces do
        local t = Instance.new("Texture")
        t.Name = name
        t.Face = face
        t.Color3, t.Transparency = color, transparency
        t.StudsPerTileU, t.StudsPerTileV = studs, studs
        if images[name] then
            t.TextureContent = images[name]
            t.Parent = p
        end
    end
    return p
end

local N = Enum.NormalId

local function write(p, face, text, color, font, angle, glow)
    local gui = Instance.new("SurfaceGui")
    gui.Face = face
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 24
    gui.MaxDistance = 260
    gui.LightInfluence = if glow then 0 else 1
    local l = Instance.new("TextLabel")
    l.Size = UDim2.fromScale(0.94, 0.84)
    l.Position = UDim2.fromScale(0.03, 0.08)
    l.BackgroundTransparency = 1
    l.Text, l.TextColor3, l.Font = text, color, font
    l.TextScaled = true
    l.Rotation = angle or 0
    l.Parent = gui
    gui.Parent = p
end

local SHOPS = { "BOULANGERIE", "PHARMACIE", "CAFÉ DE LA GARE", "ÉPICERIE", "LIBRAIRIE", "COIFFEUR", "PIZZERIA", "FLEURISTE", "PRESSING", "HÔTEL", "CORDONNERIE", "FROMAGERIE" }
local NEONS = { C(255, 120, 60), C(255, 84, 150), C(90, 220, 255), C(255, 214, 90), C(190, 130, 255) }
local TAGS = { "RAIL", "RUSH", "KOZ", "NOVA 93", "ZEK", "LA VOIE", "ORAGE", "SKEW" }
local TAG_COLORS = { C(196, 60, 120), C(40, 130, 170), C(220, 170, 40), C(230, 230, 226), C(80, 160, 80) }
local DESTINATIONS = { "CENTRE-VILLE", "GARE DU NORD", "LE PORT", "AÉROPORT" }

-- ===== Decor =====
local FRONT = 31 -- distance des facades

local function building(m, rng, side, z, w)
    local floors = rng:NextInteger(2, 5)
    local style = FACADES[rng:NextInteger(1, #FACADES)]
    local color, material = style[1], style[2]
    local trim = if rng:NextNumber() < 0.5 then C(206, 200, 188) else C(92, 92, 94)
    local shopHeight, floorHeight = 8, 8
    local h = shopHeight + floors * floorHeight + 1.5
    local mid = -z - w / 2

    -- out = distance devant la facade, y = hauteur, dz = le long de la rue
    local function face(make, depth, height, width, out, y, dz, c, mat)
        return make(m, Vector3.new(depth, height, width), at(side * (FRONT - out), y, mid + dz), c, mat)
    end

    local inward = if side > 0 then N.Left else N.Right -- face tournee vers la voie
    local wall = part(m, Vector3.new(22, h, w - 0.3), at(side * (FRONT + 11), h / 2, mid), color, material)
    grime(wall, { inward }, "streaks", C(40, 34, 28), 0.25, 22)
    grime(wall, { inward, N.Front, N.Back, N.Top }, "stains", C(50, 42, 34), 0.45, 30)
    -- corniche, acrotere, bandeaux
    face(part, 1.6, 0.9, w - 0.1, 0.1, h - 0.6, 0, trim, M.Concrete)
    face(fine, 1, 0.5, w - 0.2, 0.1, h - 1.5, 0, trim, M.Concrete)
    face(part, 1.2, 0.6, w - 0.1, 0.2, shopHeight + 0.3, 0, trim, M.Concrete)

    -- rez-de-chaussee : vitrine, porte, store
    local shop = rng:NextNumber() < 0.75
    face(part, 0.5, shopHeight, w - 0.4, 0.15, shopHeight / 2, 0, if shop then C(46, 46, 48) else C(128, 124, 116), if shop then M.Metal else M.Concrete)
    if shop then
        for _, dz in { -w * 0.27, w * 0.27 } do
            local glass = face(detail, 0.2, 4.6, w * 0.34, 0.45, 3.7, dz, C(214, 150, 84), M.Neon)
            glass.Transparency = 0.25
            face(detail, 0.3, 0.9, w * 0.36, 0.45, 0.9, dz, C(70, 66, 62), M.Slate)
        end
        local awning = AWNINGS[rng:NextInteger(1, #AWNINGS)]
        wedge(m, Vector3.new(w * 0.86, 1.5, 3), at(side * (FRONT - 1.8), 7, mid) * CFrame.Angles(0, side * math.pi / 2, 0), awning, M.Fabric)
        local sign = face(detail, 0.3, 1.7, w * 0.62, 0.7, 8.6, 0, C(22, 20, 28), M.SmoothPlastic)
        write(sign, inward, SHOPS[rng:NextInteger(1, #SHOPS)], NEONS[rng:NextInteger(1, #NEONS)], Enum.Font.GothamBlack, 0, true)
    end
    face(detail, 0.3, 5.6, 2.8, 0.5, 2.8, 0, C(66, 44, 32), M.Wood)
    face(detail, 0.2, 1.6, 2, 0.65, 4.4, 0, C(60, 74, 80), M.Glass)

    -- etages
    local columns = math.max(2, math.floor((w - 3) / 6.5))
    local balconies = rng:NextNumber() < 0.4
    for floor = 0, floors - 1 do
        local y = shopHeight + floor * floorHeight + 4.6
        for column = 1, columns do
            local dz = (column - (columns + 1) / 2) * (w - 2) / columns
            face(detail, 0.5, 5.4, 3.9, 0.05, y, dz, trim, M.Concrete)
            local lit = rng:NextNumber() < 0.34
            local glass = face(detail, 0.3, 4.7, 3.2, 0.2, y, dz, if lit then C(226, 158, 82) else C(40, 50, 66), if lit then M.Neon else M.Glass)
            glass.Reflectance = if lit then 0 else 0.28
            face(fine, 0.35, 4.7, 0.18, 0.24, y, dz, trim, M.SmoothPlastic)
            face(fine, 0.35, 0.18, 3.2, 0.24, y + 0.7, dz, trim, M.SmoothPlastic)
            face(detail, 1, 0.35, 4.4, 0.3, y - 2.8, dz, trim, M.Concrete)
            local r = rng:NextNumber()
            if balconies and column % 2 == floor % 2 then
                face(part, 2.6, 0.35, 5.6, 1.3, y - 3, dz, C(120, 118, 114), M.Concrete)
                face(detail, 0.15, 0.2, 5.6, 2.5, y - 0.9, dz, DARK, M.Metal)
                for i = -3, 3 do
                    face(fine, 0.12, 2, 0.12, 2.5, y - 1.9, dz + i * 0.9, DARK, M.Metal)
                end
            elseif r < 0.13 then -- climatiseur
                face(part, 1.3, 1.5, 2.4, 0.7, y - 2, dz, C(190, 188, 180), M.Metal)
                face(fine, 0.1, 1.1, 1.6, 1.4, y - 2, dz, C(70, 70, 70), M.Metal)
            end
        end
    end
    -- gouttiere
    cylinder(m, 0.45, h - 1, at(side * (FRONT - 0.3), h / 2, mid + w / 2 - 0.9), C(88, 86, 82), M.Metal)
    -- toit : cheminee, reservoir ou edicule
    local roof = rng:NextInteger(1, 3)
    local rx = side * (FRONT + 7)
    if roof == 1 then
        part(m, Vector3.new(3, 5, 2.4), at(rx, h + 2.5, mid + w / 4), C(118, 70, 56), M.Brick)
    elseif roof == 2 then
        cylinder(m, 6, 6, at(rx, h + 6, mid), C(104, 74, 52), M.WoodPlanks)
        for _, o in { { -2, -2 }, { -2, 2 }, { 2, -2 }, { 2, 2 } } do
            part(m, Vector3.new(0.4, 3.4, 0.4), at(rx + o[1], h + 1.7, mid + o[2]), DARK, M.Metal)
        end
    else
        part(m, Vector3.new(7, 5, 8), at(rx, h + 2.5, mid), C(140, 138, 132), M.Concrete)
        cylinder(m, 0.2, 8, at(rx, h + 8, mid), STEEL, M.Metal)
    end
end

local function tree(m, rng, x, z)
    local h = 9 + rng:NextNumber() * 3
    cylinder(m, 1, h, at(x, h / 2, z), C(82, 66, 52), M.Wood)
    part(m, Vector3.new(4, 0.3, 4), at(x, 1.05, z), C(70, 56, 44), M.Ground)
    local clumps = if lite then 7 else 14
    for i = 1, clumps do
        local a = i * 2.4
        local up = i / clumps
        local r = 2.9 * math.sqrt(1 - up * 0.9) * (0.6 + rng:NextNumber() * 0.5)
        local d = 3.2 + rng:NextNumber() * 1.8
        local shade = rng:NextInteger(0, 24)
        local cf = at(x + math.cos(a) * r, h - 0.5 + up * 5, z + math.sin(a) * r)
        part(m, Vector3.new(d, d, d), cf, C(50 + shade, 74 + shade, 36), M.LeafyGrass, Enum.PartType.Ball)
    end
end

local function car(m, rng, x, z)
    local color = CARS[rng:NextInteger(1, #CARS)]
    local function body(size, cf, c, mat, reflect)
        local p = part(m, size, at(x, 0.9, z) * cf, c, mat or M.SmoothPlastic)
        p.Reflectance = reflect or 0
    end
    body(Vector3.new(4.8, 1.5, 11.5), at(0, 1.5, 0), color, nil, 0.12)
    body(Vector3.new(4.5, 0.5, 10.6), at(0, 2.45, 0), color, nil, 0.12)
    body(Vector3.new(4, 1.5, 4.6), at(0, 3.3, 0.5), C(30, 36, 42), M.Glass, 0.25)
    body(Vector3.new(4.05, 0.25, 4.2), at(0, 4.1, 0.5), color, nil, 0.12)
    for side = -1, 1, 2 do
        local glass = wedge(m, Vector3.new(4, 1.5, 1.7), at(x, 4.2, z + 0.5 + side * 3.15) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0), C(30, 36, 42), M.Glass)
        glass.Reflectance = 0.25
        body(Vector3.new(4.9, 0.6, 0.4), at(0, 1.1, side * 5.8), C(44, 44, 46))
        for lamp = -1, 1, 2 do
            body(Vector3.new(0.9, 0.5, 0.2), at(lamp * 1.8, 1.9, side * 5.75), if side < 0 then C(230, 228, 214) else C(140, 20, 20), M.Glass)
            cylinder(m, 2, 0.8, at(x + lamp * 2.15, 1.9, z + side * 3.6) * CFrame.Angles(0, 0, math.pi / 2), C(26, 26, 28), M.Rubber)
            cylinder(m, 1.1, 0.86, at(x + lamp * 2.15, 1.9, z + side * 3.6) * CFrame.Angles(0, 0, math.pi / 2), STEEL, M.Metal)
        end
    end
end

function World:buildChunk(index)
    local rng = Random.new(index * 97)
    local lw = self.cfg.LANE_WIDTH
    local mid = -CHUNK / 2
    return model(function(m)
        -- voie ferree : ballast a ras des traverses (rien ne flotte au-dessus), traverses en beton, rails uses
        local bed = part(m, Vector3.new(34, 2, CHUNK), at(0, -1.3, mid), C(104, 98, 92), M.Pebble)
        grime(bed, { N.Top }, "stains", C(44, 36, 30), 0.3, 24)
        for lane = -1, 1 do
            local x = lane * lw
            local ballast = part(m, Vector3.new(7.6, 0.5, CHUNK), at(x, -0.3, mid), C(122, 114, 106), M.Pebble)
            grime(ballast, { N.Top }, "stains", C(70, 42, 26), 0.25, 15) -- rouille et huile
            for z = 2, CHUNK - 2, if lite then 8 else 4 do
                detail(m, Vector3.new(6.4, 0.3, 1.1), at(x, -0.15, -z), C(132, 126, 116), M.Concrete)
            end
            for side = -1, 1, 2 do
                local rx = x + side * 2.4
                fine(m, Vector3.new(0.75, 0.12, CHUNK), at(rx, 0, mid), RUST, M.CorrodedMetal)
                detail(m, Vector3.new(0.2, 0.3, CHUNK), at(rx, 0.15, mid), RUST, M.CorrodedMetal)
                local top = detail(m, Vector3.new(0.38, 0.12, CHUNK), at(rx, 0.34, mid), C(176, 178, 182), M.Metal)
                top.Reflectance = 0.15
            end
        end

        for side = -1, 1, 2 do
            -- muret et grillage le long de la voie
            local inward = if side > 0 then N.Left else N.Right
            local wall = part(m, Vector3.new(1, 3, CHUNK), at(side * 17, 0.4, mid), C(142, 138, 130), M.Concrete)
            grime(wall, { inward }, "streaks", C(34, 30, 26), 0.1, 9)
            for i = 0, 2 do -- tags
                if rng:NextNumber() < 0.7 then
                    local z = -(14 + i * 38 + rng:NextInteger(0, 14))
                    local spot = detail(m, Vector3.new(0.05, 1.8, rng:NextInteger(6, 10)), at(side * 16.47, 0.9, z), C(142, 138, 130), M.Concrete)
                    spot.Transparency = 1
                    write(spot, inward, TAGS[rng:NextInteger(1, #TAGS)], TAG_COLORS[rng:NextInteger(1, #TAG_COLORS)], Enum.Font.PermanentMarker, rng:NextInteger(-4, 4))
                end
            end
            detail(m, Vector3.new(1.3, 0.3, CHUNK), at(side * 17, 2, mid), C(160, 156, 148), M.Concrete)
            for z = 5, CHUNK, 10 do
                detail(m, Vector3.new(0.25, 3, 0.25), at(side * 17, 3.6, -z), DARK, M.Metal)
            end
            for _, y in { 3.1, 4, 5 } do
                detail(m, Vector3.new(0.1, 0.1, CHUNK), at(side * 17, y, mid), DARK, M.Metal)
            end
            -- rue, trottoir
            local road = part(m, Vector3.new(8, 2, CHUNK), at(side * 21.5, -0.1, mid), C(62, 62, 66), M.Asphalt)
            grime(road, { N.Top }, "cracks", C(18, 18, 20), 0.1, 20)
            grime(road, { N.Top }, "stains", C(24, 24, 26), 0.35, 26)
            for i = 0, 2 do -- flaques, plaques d'egout
                local z = -(20 + i * 36 + rng:NextInteger(0, 16))
                local puddle = cylinder(m, 2.5 + rng:NextNumber() * 2, 0.04, at(side * (20 + rng:NextNumber() * 3), 0.91, z), C(46, 50, 56), M.SmoothPlastic)
                puddle.Reflectance, puddle.Transparency, puddle.CastShadow = 0.45, 0.3, false
            end
            cylinder(m, 1.8, 0.05, at(side * 21, 0.92, -72), C(58, 54, 50), M.DiamondPlate)
            for z = 6, CHUNK, 12 do
                detail(m, Vector3.new(0.3, 0.05, 5), at(side * 18.6, 0.93, -z), C(200, 198, 188), M.Concrete)
            end
            part(m, Vector3.new(0.6, 2.4, CHUNK), at(side * 25.6, 0, mid), C(164, 160, 152), M.Concrete)
            local pavement = part(m, Vector3.new(60, 2.3, CHUNK), at(side * 55.8, -0.05, mid), C(134, 130, 124), M.Pavement)
            grime(pavement, { N.Top }, "stains", C(40, 36, 32), 0.4, 18)
            grime(pavement, { N.Top }, "cracks", C(50, 46, 42), 0.35, 28)
            -- banc et poubelle
            for i = 0, 2 do
                detail(m, Vector3.new(0.45, 0.15, 5), at(side * (28.4 + i * 0.55), 2.6, -42), C(112, 74, 46), M.Wood)
            end
            for _, z in { -40.2, -43.8 } do
                part(m, Vector3.new(1.6, 1.5, 0.25), at(side * 29, 1.8, z), DARK, M.Metal)
            end
            cylinder(m, 1.4, 2.4, at(side * 29, 2.3, -47), C(44, 66, 52), M.Metal)

            local z = 0
            while z < CHUNK - 1 do
                local w = rng:NextInteger(22, 32)
                if CHUNK - z - w < 20 then
                    w = CHUNK - z
                    if w > 40 then
                        w /= 2
                    end
                end
                building(m, rng, side, z, w)
                z += w
            end
            -- immeubles plus hauts a l'arriere-plan
            for i = 0, 1 do
                local h = rng:NextInteger(50, 95)
                local z2 = -30 - i * 60
                part(m, Vector3.new(26, h, 40), at(side * 84, h / 2, z2), C(128, 132, 138), M.Concrete)
                for y = 30, h - 5, 7 do
                    detail(m, Vector3.new(0.5, 3.4, 38), at(side * 70.8, y, z2), C(62, 76, 88), M.Glass)
                end
            end
            -- arbres, lampadaires, voitures garees
            tree(m, rng, side * 28, -(18 + rng:NextInteger(0, 10)))
            tree(m, rng, side * 28, -(78 + rng:NextInteger(0, 10)))
            car(m, rng, side * 22.6, -(14 + rng:NextInteger(0, 12)))
            car(m, rng, side * 22.6, -(50 + rng:NextInteger(0, 12)))
            if rng:NextNumber() < 0.7 then
                car(m, rng, side * 22.6, -(88 + rng:NextInteger(0, 12)))
            end
            cylinder(m, 0.5, 19, at(side * 26.6, 10, -55), C(52, 56, 58), M.Metal)
            detail(m, Vector3.new(4.5, 0.25, 0.25), at(side * 24.6, 19.3, -55), C(52, 56, 58), M.Metal)
            detail(m, Vector3.new(2, 0.35, 0.9), at(side * 22.8, 19.2, -55), C(255, 214, 150), M.Neon)
            local glow = Instance.new("PointLight")
            glow.Color, glow.Range, glow.Brightness = C(255, 190, 120), 34, 1.6
            glow.Parent = part(m, Vector3.new(0.5, 0.5, 0.5), at(side * 22.8, 17, -55), DARK)
            glow.Parent.Transparency = 1
            -- poteau de catenaire
            part(m, Vector3.new(0.8, 44, 0.8), at(side * 15.8, 21, -100), C(98, 104, 104), M.Metal)
        end
        -- portique et cables, plus hauts que le jetpack
        for _, y in { 41, 43 } do
            part(m, Vector3.new(32, 0.5, 0.5), at(0, y, -100), C(98, 104, 104), M.Metal)
        end
        for x = -14, 14, 4 do
            detail(m, Vector3.new(0.2, 2.8, 0.2), at(x, 42, -100) * CFrame.Angles(0, 0, if x % 8 == 2 then 0.9 else -0.9), C(98, 104, 104), M.Metal)
        end
        for lane = -1, 1 do
            detail(m, Vector3.new(0.3, 2, 0.3), at(lane * lw, 40, -100), C(112, 60, 44), M.SmoothPlastic)
            detail(m, Vector3.new(0.1, 0.1, CHUNK), at(lane * lw, 39, mid), DARK, M.Metal)
        end
    end)
end

-- L'agent de securite qui te poursuit quand tu trebuches
function World:buildGuard()
    self.guardNear, self.guardPhase = 0, 0
    self.guard = Human.new({
        skin = C(178, 128, 100), hair = C(36, 30, 28), eyes = C(70, 62, 50), cap = C(28, 36, 54),
        top = C(30, 38, 56), topDark = C(20, 24, 36), vest = C(186, 196, 52),
        pants = C(32, 35, 44), pantsWorn = C(44, 48, 58), shoe = C(22, 22, 24), sole = C(40, 40, 42),
    }, self.folder)
end

-- ===== Objets de la course =====
local function buildTrain(cfg, cars, colorIndex, moving)
    local color = TRAIN_COLORS[colorIndex]
    local h = cfg.TRAIN_HEIGHT
    local silver = C(168, 172, 176)
    return model(function(m)
        local function side(size, x, y, z, c, mat, reflect)
            for s = -1, 1, 2 do
                local p = detail(m, size, at(s * x, y, z), c, mat)
                p.Reflectance = reflect or 0
            end
        end
        for car = 0, cars - 1 do
            local len = cfg.CAR_LENGTH - 1.2
            local z = -(car * cfg.CAR_LENGTH + cfg.CAR_LENGTH / 2)
            -- caisse en acier, toit aux bords biseautes
            local shell = part(m, Vector3.new(7.4, 7.6, len), at(0, 6, z), silver, M.Metal)
            shell.Reflectance = 0.08
            grime(shell, { N.Left, N.Right }, "streaks", C(52, 44, 36), 0.3, 16)
            local top = part(m, Vector3.new(5.8, 1.2, len), at(0, h - 0.6, z), C(112, 114, 118), M.Metal)
            grime(top, { N.Top }, "stains", C(48, 40, 34), 0.15, 13)
            for s = -1, 1, 2 do
                local plate = detail(m, Vector3.new(0.05, 0.7, 3), at(s * 3.76, 2.6, z), silver, M.Metal)
                write(plate, if s > 0 then N.Right else N.Left, `M{colorIndex} · {colorIndex * 1207 + car}`, DARK, Enum.Font.RobotoMono)
            end
            for s = -1, 1, 2 do
                wedge(m, Vector3.new(len, 1.2, 0.8), at(s * 3.3, h - 0.6, z) * CFrame.Angles(0, -s * math.pi / 2, 0), C(128, 130, 134), M.Metal)
            end
            for rz = -16, 16, 4 do
                fine(m, Vector3.new(5.8, 0.08, 0.25), at(0, h + 0.03, z + rz), C(86, 88, 92), M.Metal)
            end
            -- bandes de couleur et nervures
            side(Vector3.new(0.12, 1.3, len), 3.72, 3.4, z, color, M.SmoothPlastic, 0.05)
            side(Vector3.new(0.12, 0.35, len), 3.72, 9.4, z, color, M.SmoothPlastic, 0.05)
            side(Vector3.new(0.14, 0.12, len), 3.72, 4.5, z, C(128, 130, 134), M.Metal)
            -- portes et fenetres
            for d = -1, 1 do
                side(Vector3.new(0.16, 6.2, 4.2), 3.74, 5.6, z + d * 13, C(120, 124, 128), M.Metal, 0.05)
                for leaf = -1, 1, 2 do
                    side(Vector3.new(0.16, 2.8, 1.4), 3.8, 7, z + d * 13 + leaf * 0.98, C(28, 34, 40), M.Glass, 0.25)
                end
                side(Vector3.new(0.18, 6.2, 0.1), 3.8, 5.6, z + d * 13, C(30, 30, 32), M.Rubber)
            end
            for d = -1, 1, 2 do
                side(Vector3.new(0.14, 3.2, 7.4), 3.72, 7, z + d * 6.5, C(52, 54, 58), M.Metal)
                side(Vector3.new(0.16, 2.7, 6.9), 3.76, 7, z + d * 6.5, C(206, 168, 112), M.Neon)
            end
            -- chassis, bogies, roues
            part(m, Vector3.new(6.2, 0.8, len - 1), at(0, 1.9, z), DARK, M.Metal)
            part(m, Vector3.new(5.6, 1.2, 9), at(0, 1.1, z), C(52, 50, 48), M.CorrodedMetal)
            for d = -1, 1, 2 do
                part(m, Vector3.new(5.8, 0.7, 6), at(0, 1.3, z + d * 13), C(58, 52, 48), M.CorrodedMetal)
                for axle = -1, 1, 2 do
                    for s = -1, 1, 2 do
                        cylinder(m, 1.8, 0.5, at(s * 2.5, 1.2, z + d * 13 + axle * 2) * CFrame.Angles(0, 0, math.pi / 2), C(74, 68, 64), M.Metal)
                    end
                end
            end
            if car > 0 then -- soufflet entre deux voitures
                part(m, Vector3.new(5, 7, 1.6), at(0, 5.8, -car * cfg.CAR_LENGTH), C(30, 30, 32), M.Rubber)
            end
        end
        -- cabine
        local nose = part(m, Vector3.new(7.3, 2.8, 0.5), at(0, 3.5, -0.4), color, M.SmoothPlastic)
        nose.Reflectance = 0.06
        grime(nose, { N.Back }, "stains", C(30, 26, 24), 0.3, 7)
        part(m, Vector3.new(7.1, 5, 0.3), at(0, 7.3, -0.4), C(40, 42, 46), M.Metal)
        for s = -1, 1, 2 do
            local glass = detail(m, Vector3.new(3.1, 3, 0.2), at(s * 1.65, 7.2, -0.2), C(24, 30, 36), M.Glass)
            glass.Reflectance = 0.3
            detail(m, Vector3.new(0.1, 2, 0.1), at(s * 1.6, 6.7, -0.05) * CFrame.Angles(0, 0, s * 0.5), C(16, 16, 16), M.Rubber)
            cylinder(m, 1.1, 0.2, at(s * 2.5, 3.9, -0.1) * CFrame.Angles(math.pi / 2, 0, 0), C(60, 62, 66), M.Metal)
            local lamp = cylinder(m, 0.8, 0.25, at(s * 2.5, 3.9, -0.05) * CFrame.Angles(math.pi / 2, 0, 0), if moving then C(255, 244, 214) else C(120, 30, 28), if moving then M.Neon else M.Glass)
            if moving then
                local light = Instance.new("PointLight")
                light.Color, light.Range, light.Brightness = C(255, 236, 200), 18, 1.5
                light.Parent = lamp
            end
            cylinder(m, 0.9, 0.7, at(s * 2.3, 2, 0.1) * CFrame.Angles(math.pi / 2, 0, 0), C(70, 70, 72), M.Metal)
        end
        local screen = detail(m, Vector3.new(5, 0.95, 0.2), at(0, 9.3, -0.2), C(14, 14, 16), M.SmoothPlastic)
        write(screen, N.Back, DESTINATIONS[colorIndex], C(255, 164, 50), Enum.Font.RobotoMono, 0, true)
        part(m, Vector3.new(6.8, 0.7, 0.8), at(0, 1.9, -0.3), C(48, 48, 50), M.Metal)
        part(m, Vector3.new(0.9, 0.7, 1), at(0, 1.2, 0), C(70, 62, 56), M.CorrodedMetal)
    end)
end

-- planche rouge et blanche, un peu usee
local function stripes(m, width, height, y, z)
    for i = 0, 5 do
        local w = width / 6
        detail(m, Vector3.new(w, height, 0.3), at(-width / 2 + w * (i + 0.5), y, z), if i % 2 == 0 then C(164, 36, 30) else C(214, 210, 200), M.SmoothPlastic)
    end
end

local BUILDERS = {
    train = function(cfg, o)
        return buildTrain(cfg, o.cars, o.color, o.moving)
    end,
    ramp = function(cfg)
        return model(function(m)
            local len, h = cfg.RAMP_LENGTH, cfg.TRAIN_HEIGHT
            wedge(m, Vector3.new(6.6, h - 0.4, len), at(0, h / 2 - 0.2, -len / 2) * CFrame.Angles(0, math.pi, 0), C(96, 92, 88), M.CorrodedMetal)
            local long = math.sqrt(len * len + h * h)
            local slope = at(0, h / 2, -len / 2) * CFrame.Angles(math.atan2(h, len), 0, 0)
            part(m, Vector3.new(7, 0.3, long), slope * at(0, -0.15, 0), C(138, 134, 126), M.DiamondPlate)
            for side = -1, 1, 2 do
                part(m, Vector3.new(0.4, 0.5, long), slope * at(side * 3.5, 0, 0), C(200, 150, 34), M.Metal)
            end
            for i = -3, 3 do
                detail(m, Vector3.new(6.4, 0.12, 0.3), slope * at(0, 0.05, i * 2.6), C(200, 150, 34), M.Metal)
            end
        end)
    end,
    -- barrieres larges : on peut sauter par-dessus ou courir sur le plateau
    low = function(cfg)
        return model(function(m)
            local h, len = cfg.LOW_TOP, cfg.BARRIER_LENGTH
            part(m, Vector3.new(8.6, 0.35, len), at(0, h - 0.175, -len / 2), C(150, 112, 72), M.WoodPlanks)
            for _, z in { -0.2, 0.2 - len } do
                stripes(m, 8.6, 1.1, h - 0.95, z)
                stripes(m, 8.6, 0.7, h - 2.3, z)
            end
            for side = -1, 1, 2 do
                for _, z in { -0.55, 0.55 - len } do
                    part(m, Vector3.new(0.4, h - 0.35, 0.4), at(side * 3.9, (h - 0.35) / 2, z), C(120, 122, 126), M.Metal)
                end
                part(m, Vector3.new(0.9, 0.5, len - 0.6), at(side * 3.7, 0.25, -len / 2), C(96, 82, 58), M.Fabric) -- sac de sable
                cylinder(m, 0.3, 0.6, at(side * 3.9, h - 0.95, 0.15) * CFrame.Angles(0, math.pi / 2, 0), C(255, 160, 30), M.Neon)
            end
        end)
    end,
    high = function(cfg)
        return model(function(m)
            local b, t, len = cfg.HIGH_BOTTOM, cfg.HIGH_TOP, cfg.BARRIER_LENGTH
            part(m, Vector3.new(8.6, 0.35, len), at(0, t - 0.175, -len / 2), STEEL, M.DiamondPlate)
            for _, z in { -0.2, 0.2 - len } do
                part(m, Vector3.new(8.6, t - b - 1.15, 0.4), at(0, (b + 0.8 + t - 0.35) / 2, z), C(28, 66, 118), M.Metal)
                stripes(m, 8.6, 0.8, b + 0.4, z)
            end
            -- fleches : on passe dessus ou dessous
            for side = -1, 1, 2 do
                local x, y = side * 1.6, (b + 0.8 + t - 0.35) / 2
                detail(m, Vector3.new(0.3, 1.3, 0.1), at(x, y, 0.05), C(226, 226, 220), M.SmoothPlastic)
                for tip = -1, 1, 2 do
                    detail(m, Vector3.new(0.3, 0.85, 0.1), at(x + tip * 0.27, y + side * 0.38, 0.07) * CFrame.Angles(0, 0, side * tip * 0.75), C(226, 226, 220), M.SmoothPlastic)
                end
                for _, z in { -0.5, 0.5 - len } do
                    part(m, Vector3.new(0.45, t - 0.35, 0.45), at(side * 4.05, (t - 0.35) / 2, z), C(108, 112, 116), M.Metal)
                end
                part(m, Vector3.new(0.8, 0.5, len), at(side * 4.05, 0.25, -len / 2), C(140, 136, 128), M.Concrete)
            end
        end)
    end,
    power = function(_, o)
        return model(function(m)
            local color = POWER_COLORS[o.power]
            local ball = part(m, Vector3.new(4.6, 4.6, 4.6), CFrame.new(), color, Enum.Material.ForceField, Enum.PartType.Ball)
            ball.Transparency = 0.35
            ball.CastShadow = false
            local white = C(255, 255, 255)
            if o.power == "repel" then
                part(m, Vector3.new(2.6, 0.8, 0.8), at(0, 0.9, 0), color)
                for side = -1, 1, 2 do
                    part(m, Vector3.new(0.8, 1.6, 0.8), at(side * 0.9, 0, 0), color)
                    part(m, Vector3.new(0.8, 0.6, 0.8), at(side * 0.9, -1, 0), white)
                end
            elseif o.power == "sneakers" then
                part(m, Vector3.new(1.2, 0.5, 2.8), at(0, -0.7, 0), white)
                part(m, Vector3.new(1.1, 0.8, 2.6), at(0, -0.1, 0), color)
                part(m, Vector3.new(1.1, 1, 1.2), at(0, 0.7, 0.7), color)
            elseif o.power == "slow" then
                -- une horloge
                part(m, Vector3.new(0.5, 3, 3), CFrame.Angles(0, math.pi / 2, 0), white, nil, Enum.PartType.Cylinder)
                part(m, Vector3.new(0.3, 1.2, 0.7), at(0, 0.5, 0), color)
                part(m, Vector3.new(1, 0.3, 0.7), at(0.4, 0, 0), color)
            else
                for side = -1, 1, 2 do
                    part(m, Vector3.new(1, 2, 1), at(side * 0.65, 0.2, 0), white)
                    part(m, Vector3.new(0.7, 0.8, 0.7), at(side * 0.65, -1.2, 0), C(255, 130, 30), Enum.Material.Neon)
                end
            end
        end)
    end,
    coin = function()
        if coinModel then
            return coinModel:Clone()
        end
        -- version simple si Roblox refuse les maillages : tranche epaisse, coeur plus clair, losange en relief
        local p = part(nil, Vector3.new(0.34, 2.3, 2.3), CFrame.new(), GOLD, M.SmoothPlastic, Enum.PartType.Cylinder)
        p.Reflectance = 0.2
        local heart = detail(p, Vector3.new(0.38, 1.75, 1.75), CFrame.new(), C(226, 150, 24), M.SmoothPlastic, Enum.PartType.Cylinder)
        heart.Reflectance = 0.1
        local mark = detail(p, Vector3.new(0.46, 0.8, 0.8), CFrame.Angles(math.pi / 4, 0, 0), C(255, 206, 84), M.Neon)
        return p
    end,
}

local function poolKey(o)
    if o.kind == "train" then
        return `train{o.cars}{o.color}{o.moving and "m" or ""}`
    end
    return o.kind .. (o.power or "")
end

function World:spawn(o)
    local key = poolKey(o)
    local pool = self.pools[key]
    local inst = pool and table.remove(pool) or BUILDERS[o.kind](self.cfg, o)
    local view = { inst = inst, obj = o, key = key }
    if o.kind == "coin" then
        -- position de chaque morceau par rapport a la piece
        view.parts = {}
        for _, piece in inst:GetChildren() do
            if piece:IsA("BasePart") then
                table.insert(view.parts, { part = piece, offset = inst.CFrame:ToObjectSpace(piece.CFrame) })
            end
        end
    end
    self.views[o.id] = view
    if o.kind ~= "coin" and o.kind ~= "power" then
        self:placeObstacle(view)
    end
    inst.Parent = self.folder
end

function World:placeObstacle(view)
    local o = view.obj
    view.inst:PivotTo(CFrame.new(o.lane * self.cfg.LANE_WIDTH, 0, self:toWorld(self.sim:nearOf(o, self.sim.viewZ))))
end

function World:remove(o)
    local view = self.views[o.id]
    if view then
        self.views[o.id] = nil
        view.inst.Parent = nil
        self.pools[view.key] = self.pools[view.key] or {}
        table.insert(self.pools[view.key], view.inst)
    end
end

function World:toWorld(z)
    return self.origin - z
end

-- Nouvelle course
function World:reset(sim)
    for _, view in table.clone(self.views) do
        self:remove(view.obj)
    end
    self.sim = sim
    self.intro = nil
    self.origin = 0
    self.guardNear = 0
    for _, chunk in self.chunks do
        chunk.index = nil
    end
end

function World:update(dt, paused)
    local sim = self.sim
    local rebased = false
    if sim.viewZ - self.origin > REBASE then
        self.origin += REBASE
        rebased = true
    end

    -- le decor tourne en boucle
    local first = math.floor(sim.viewZ / CHUNK) + (if self.intro then self.intro.shift else -1)
    for i = first, first + CHUNKS - 1 do
        local chunk = self.chunks[i % CHUNKS + 1]
        if chunk.index ~= i or rebased then
            chunk.index = i
            chunk.model:PivotTo(CFrame.new(0, 0, self:toWorld(i * CHUNK)))
        end
    end

    local lw = self.cfg.LANE_WIDTH
    local now = os.clock()
    local coins, frames = {}, {}
    for _, view in self.views do
        local o = view.obj
        if o.kind == "coin" or o.kind == "power" then
            local pos = Vector3.new(o.lane * lw, o.y, self:toWorld(o.z))
            if o.push > 0 then -- repoussee : elle part en l'air, loin du joueur
                pos += Vector3.new((if pos.X < sim.viewX then -1 else 1) * o.push * 10, o.push * 16, -o.push * 14)
            end
            local cf = CFrame.new(pos) * CFrame.Angles(0, now * 3 - o.z * 0.05, 0)
            if o.kind == "coin" then
                table.insert(coins, view.inst)
                table.insert(frames, cf)
                for _, piece in view.parts do
                    table.insert(coins, piece.part)
                    table.insert(frames, cf * piece.offset)
                end
            else
                view.inst:PivotTo(cf + Vector3.new(0, math.sin(now * 4) * 0.4, 0))
            end
        elseif o.moving or rebased then
            self:placeObstacle(view)
        end
    end
    workspace:BulkMoveTo(coins, frames, Enum.BulkMoveMode.FireCFrameChanged)
    self:updateGuard(if paused then 0 else dt)
end

function World:updateGuard(dt)
    local sim = self.sim
    if self.intro then -- pendant le film, c'est lui qui place l'agent
        local spot = self.intro.guard
        self.guard.folder.Parent = if spot then self.folder else nil
        if spot then
            self.guardPhase += dt * 13
            self.guard:blend(Human.POSES.run(self.guardPhase, 0.7), dt, 40)
            self.guard:place(CFrame.new(spot.x, 0, self:toWorld(sim.viewZ - spot.back)))
        end
        return
    end
    local wanted = (sim.stumble > 0 or sim.dead or (sim.started and sim.time < 2.5)) and sim.powers.jet <= 0
    self.guardNear = math.clamp(self.guardNear + (if wanted then dt * 2.5 else -dt), 0, 1)
    self.guard.folder.Parent = if self.guardNear > 0 then self.folder else nil
    if self.guardNear <= 0 then
        return
    end
    -- il court a cote du joueur pour ne pas le cacher
    local side = if sim.viewX > 2 then -1 else 1
    self.guardSide = (self.guardSide or 1) + (side - (self.guardSide or 1)) * (1 - math.exp(-dt * 6)) -- passe de l'autre cote en douceur
    local back = 24 - self.guardNear * 20
    local base = CFrame.new(sim.viewX + self.guardSide * 3.6, 0, self:toWorld(sim.viewZ - back)) * CFrame.Angles(0, if sim.dead then side * 0.8 else 0, 0)
    self.guardPhase += dt * 13
    self.guard:blend(if sim.dead then Human.POSES.idle(self.guardPhase * 0.1) else Human.POSES.run(self.guardPhase, 0.5), dt, if sim.dead then 8 else 40)
    self.guard:place(base)
end

return World
