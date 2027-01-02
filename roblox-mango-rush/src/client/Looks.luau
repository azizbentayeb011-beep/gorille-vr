--[[
    COIN RUNNER - tenues et capes
    Couleurs et motifs de chaque skin et de chaque cape de la boutique.
    Les prix et les noms sont dans Config (CAPES et SKINS).
]]
local C = Color3.fromRGB
local Looks = {}

local function smooth(a, b, x)
    local t = math.clamp((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
end

local function shade(color, k)
    return Color3.new(math.clamp(color.R * k, 0, 1), math.clamp(color.G * k, 0, 1), math.clamp(color.B * k, 0, 1))
end

-- ===== Motifs : position 3D -> couleur =====
local function camo(x, y, z)
    local a = math.noise(x * 2.1, y * 1.7, z * 2.1 + 3)
    local b = math.noise(x * 2.6 + 9, y * 2.2, z * 2.6)
    local c = math.noise(x * 3.1, y * 2.6 + 5, z * 3.1)
    local color = C(128, 130, 84)
    color = color:Lerp(C(78, 90, 50), smooth(0.02, 0.08, a))
    color = color:Lerp(C(96, 74, 48), smooth(0.14, 0.2, b))
    return color:Lerp(C(30, 32, 24), smooth(0.24, 0.3, c))
end

local function galaxy(x, y, z)
    local a = math.noise(x * 1.1, y * 1.1, z * 1.1) + 0.5 * math.noise(x * 2.7, y * 2.7, z * 2.7)
    local b = math.noise(x * 1.5 + 7, y * 1.3, z * 1.5)
    local color = C(14, 10, 44):Lerp(C(72, 34, 190), smooth(-0.25, 0.35, a))
    color = color:Lerp(C(232, 70, 190), 0.85 * smooth(0.08, 0.45, b))
    color = color:Lerp(C(40, 190, 255), 0.7 * smooth(0.12, 0.5, -b))
    return color:Lerp(C(255, 255, 255), smooth(0.4, 0.55, math.noise(x * 9, y * 9, z * 9))) -- etoiles
end

-- Applique un motif aux tissus gris ; les details colores ou blancs restent.
-- pattern(x, y, z, morceau) : morceau = nom du maillage ("Chest", "ShinL"...)
local function printed(pattern)
    return function(p, base, name)
        local low, high = math.min(base.R, base.G, base.B), math.max(base.R, base.G, base.B)
        if high - low > 0.08 or high > 0.78 then
            return base
        end
        return shade(pattern(p.X, p.Y, p.Z, name or ""), high * 2)
    end
end

local function within(v, from, to)
    return v > from and v < to
end

-- Teddy : blouson d'universite bleu nuit, manches creme, grand C sur le coeur
local function varsity(x, y, z, name)
    local NAVY, CREAM, GOLD = C(28, 44, 96), C(238, 228, 204), C(244, 176, 40)
    if name == "Chest" then
        if y < -0.1 then
            return if within(y, -0.2, -0.15) or within(y, -0.28, -0.24) then GOLD else NAVY
        end
        local dx, dy = x - 0.33, y - 0.86
        local r = math.sqrt(dx * dx + dy * dy)
        if z < 0 and within(r, 0.1, 0.19) and not (dx < 0 and math.abs(dy) < 0.075) then
            return GOLD
        end
        return NAVY
    elseif name:find("ForeArm") and y < -0.66 then
        return if within(y, -0.76, -0.71) then GOLD else NAVY
    elseif name:find("Arm") then
        return CREAM
    end
    return C(150, 154, 166) -- capuche grise
end

-- Soldat : camouflage, gilet tactique, genouilleres
local function soldier(x, y, z, name)
    local GEAR = C(46, 48, 42)
    if name == "Chest" and y < 1.22 and y > -0.05 then
        local pouch = z < 0 and within(y, 0.08, 0.5)
        if math.abs(y - 0.56) < 0.03 or (pouch and math.abs((x * 2.6) % 1 - 0.5) > 0.43) then
            return C(22, 23, 20)
        end
        return if pouch then C(64, 66, 54) else GEAR
    elseif name:find("Shin") and y > -0.34 and z < 0.02 then
        return GEAR
    end
    return camo(x, y, z)
end

-- Galaxie : la nebuleuse devient cyan aux poignets et aux chevilles
local function cosmic(x, y, z, name)
    local color = galaxy(x, y, z)
    local k = if name:find("ForeArm") then smooth(-0.15, -0.8, y) elseif name:find("Shin") then smooth(-0.2, -1.1, y) else 0
    return color:Lerp(C(60, 220, 255), 0.85 * k)
end

-- Neon : combinaison noire, chevrons et anneaux du cyan au rose
local function neon(x, y, z, name)
    local INK = C(18, 18, 26)
    local function glow(k)
        return C(0, 236, 255):Lerp(C(255, 46, 170), math.clamp(k, 0, 1))
    end
    if name == "Chest" then
        local k = (y - math.abs(x) * 0.7 - 0.05) / 0.3
        return if k > 0 and k < 3.4 and k % 1 < 0.28 then glow(k / 3) else INK
    elseif name == "Hood" then
        return if within(math.abs(x), 0.13, 0.185) then glow(0.5 - y) else INK
    elseif name:find("Arm") or name:find("Shin") then
        return if within((-y / 0.34) % 1, 0.4, 0.58) then glow(-y) else INK
    end
    return INK
end

-- Glace : neige en haut, stalactites qui coulent sur un bleu profond
local function frost(x, y, z, name)
    local SNOW, ICE, DEEP = C(240, 250, 255), C(120, 206, 250), C(24, 92, 200)
    local a = math.atan2(x, -z) / math.pi
    local function spike(count)
        local k = (a * count) % 1
        return (1 - math.abs(k * 2 - 1)) * (0.55 + 0.45 * math.sin(math.floor(a * count) * 2.4))
    end
    if name == "Hood" then
        return SNOW:Lerp(ICE, smooth(0.1, -0.5, y))
    end
    local edge = if name == "Chest" then 0.95 - 0.6 * spike(7)
        elseif name:find("Arm") then -0.35 - 0.4 * spike(4)
        elseif name:find("Shin") then -1.3
        else 0.05 - 0.35 * spike(5)
    if y > edge then
        return SNOW
    end
    return ICE:Lerp(DEEP, smooth(0, if name == "Chest" then 1 else 0.8, edge - y))
end

-- Dragon : ecailles rouges, ventre dore
local function dragon(x, y, z, name)
    local hood = name == "Hood"
    if name == "Chest" and z < 0 and math.abs(x) < 0.3 - math.abs(y - 0.6) * 0.1 then
        return if (y / 0.17) % 1 < 0.16 then C(120, 66, 14) else C(238, 168, 50)
    end
    local size = if hood then 0.15 else 0.2
    local around = math.atan2(x, -z) * (if hood then 0.45 elseif name == "Chest" then 0.6 else 0.25)
    local row = math.floor(y / size)
    local fx, fy = (around / size + row * 0.5) % 1 - 0.5, (y / size) % 1
    local r = math.sqrt(fx * fx * 1.5 + (1 - fy) ^ 2 * 0.8)
    return C(232, 48, 30):Lerp(C(70, 6, 14), smooth(0.25, 0.85, r))
end

-- Or : losanges matelasses
local function quilted(x, y, z, name)
    if name ~= "Chest" and name ~= "Hood" then
        return C(246, 190, 62)
    end
    local a = math.atan2(x, -z) * 0.6
    local u, v = ((a + y) / 0.36) % 1, ((a - y) / 0.36) % 1
    local line = math.min(u, 1 - u, v, 1 - v)
    return C(178, 112, 22):Lerp(C(255, 204, 78), smooth(0.02, 0.14, line))
end

-- Volcan : pierre noire fendue, la lave brille dans les fissures
local function volcano(x, y, z, name)
    local rock = C(44, 38, 42):Lerp(C(70, 62, 66), smooth(-0.2, 0.5, math.noise(x * 4, y * 4, z * 4)))
    local size = if name == "Hood" then 2.3 else 1.5
    local a = math.abs(math.noise(x * size + 3, y * size, z * size))
    local b = math.abs(math.noise(x * size * 1.5, y * size * 1.5 + 8, z * size * 1.5))
    local heat = math.max(smooth(0.05, 0.012, a), 0.6 * smooth(0.03, 0.006, b))
    rock = rock:Lerp(C(150, 30, 12), smooth(0.13, 0.03, a))
    return rock:Lerp(C(255, 120, 20):Lerp(C(255, 220, 90), smooth(0.5, 1, heat)), heat)
end

-- Aviateur : cuir patine, pieces cousues
local function leather(x, y, z, name)
    local wear = math.noise(x * 3, y * 3, z * 3) + 0.5 * math.noise(x * 8, y * 8, z * 8)
    local color = C(104, 62, 36):Lerp(C(150, 96, 58), smooth(-0.15, 0.6, wear))
    if name == "Hood" and math.abs(x) < 0.3 and math.abs(math.abs(x) - 0.2) < 0.012 then
        return C(224, 190, 140)
    elseif name == "Chest" and z < 0 and (math.abs(math.abs(x) - 0.42) < 0.012 or math.abs(y - 0.35) < 0.012) then
        return C(224, 190, 140)
    elseif name:find("Shin") or name:find("Thigh") or name == "Pelvis" then
        return C(92, 92, 70)
    end
    return color
end

-- Renard : poil roux, plastron blanc, pattes brunes
local function fox(x, y, z, name)
    local fur = C(232, 112, 30):Lerp(C(196, 76, 18), smooth(-0.1, 0.5, math.noise(x * 7, y * 3, z * 7)))
    local WHITE, BROWN = C(246, 238, 226), C(74, 40, 28)
    local zig = 0.06 * math.abs((x * 7) % 1 - 0.5) + 0.06 * math.abs((y * 6) % 1 - 0.5)
    if name == "Chest" then
        return fur:Lerp(WHITE, smooth(0.02, -0.02, math.abs(x) - 0.36 + 0.16 * math.abs(y - 0.7) + zig) * smooth(0, -0.1, z))
    elseif name == "Hood" then
        return fur:Lerp(WHITE, smooth(0.03, -0.03, y + 0.16 + zig) * smooth(0.1, -0.05, z))
    elseif name:find("ForeArm") then
        return fur:Lerp(BROWN, smooth(-0.3, -0.42, y + zig))
    elseif name:find("Shin") then
        return fur:Lerp(BROWN, smooth(-0.1, -0.22, y + zig))
    end
    return fur
end

-- Lagon : doudoune a boudins, du turquoise au bleu nuit
local function lagoon(x, y, z, name)
    local deep, sea = C(16, 44, 84), C(24, 190, 184)
    local k = if name == "Chest" then smooth(-0.1, 1.2, y) elseif name:find("Arm") then smooth(-1, 0.1, y) else 0
    local color = deep:Lerp(sea, k)
    local band = (y / 0.27) % 1
    if name == "Chest" or name:find("Arm") then
        color = shade(color, 0.62 + 0.45 * math.sin(band * math.pi) ^ 0.5)
    end
    return color
end

-- ===== Skins =====
-- corps de dessin anime : grosse tete, buste court, gros poings. Sweat a capuche ample, sangle en travers,
-- pantalon large, grosses chaussures et cagoule qui ne laisse voir que les yeux. Tous les skins ont la meme forme.
local BASE = {
    cartoon = true, handSize = 1.8,
    -- longueur des membres par rapport a un adulte (voir Human)
    long = { spine = 0.8, arm = 0.74, fore = 0.68, thigh = 0.66, shin = 0.68 },
    scale = 0.95, girth = 1, shoulders = 1.06, headSize = 1.64, young = true, hood = true, plain = true,
    topWide = 1.1, pantsWide = 1.16, shoeSize = 1.6,
    skin = C(178, 112, 70), hair = C(44, 28, 24), mask = C(17, 17, 20), trim = C(40, 41, 47), strap = C(52, 53, 60), glove = C(20, 20, 23), eyes = C(92, 50, 28),
    -- tenue full noir : seuls de petits ecarts de noir dessinent les details
    top = C(35, 36, 42), topDark = C(18, 18, 22), yoke = C(19, 19, 23), accent = C(58, 59, 67),
    cord = C(150, 152, 160),
    pants = C(32, 33, 39), pantsWorn = C(48, 50, 58),
    shoe = C(22, 22, 25), sole = C(66, 68, 76),
}

local function skin(changes)
    return setmetatable(changes, { __index = BASE })
end

-- tissus gris : le motif (printed) donne la couleur, le gris donne les plis
local G, G2, G3 = C(128, 128, 128), C(100, 100, 100), C(114, 114, 114)
local function patterned(pattern, changes)
    changes.top, changes.topDark, changes.yoke = G, G2, G3
    changes.pants, changes.pantsWorn = changes.pants or G3, changes.pantsWorn or G
    changes.plain, changes.trim = false, changes.trim or changes.accent
    changes.paint = printed(pattern)
    return skin(changes)
end

Looks.skins = {
    -- full noir, liseres reflechissants, gants, semelles blanches, lacets bleus
    ninja = skin({ sole = C(226, 228, 234), shoe = C(20, 20, 23), eyes = C(44, 128, 236), cord = C(214, 216, 222), line = C(178, 184, 198), lace = C(60, 176, 255) }),
    -- sweat rouge uni, bas blanc cotele, lisere jaune a la poche, cagoule verte
    street = skin({
        top = C(214, 26, 24), topDark = C(150, 14, 16), accent = C(214, 26, 24), trim = C(226, 226, 230), cord = C(240, 240, 244), piping = C(240, 186, 50),
        mask = C(24, 74, 40), skin = C(224, 172, 142), hair = C(112, 60, 34), eyes = C(52, 118, 226),
        pants = C(32, 37, 54), pantsWorn = C(56, 64, 90), shoe = C(38, 39, 45), sole = C(112, 116, 130),
    }),
    casual = patterned(varsity, {
        mask = C(20, 30, 70), accent = C(244, 176, 40), cord = C(240, 240, 244),
        hair = C(92, 56, 30), eyes = C(70, 112, 150), pants = C(48, 74, 128), pantsWorn = C(116, 148, 200),
        shoe = C(240, 240, 244), sole = C(244, 176, 40),
    }),
    soldat = patterned(soldier, {
        mask = C(52, 58, 38), accent = C(170, 132, 72), cord = C(170, 132, 72),
        shoe = C(104, 80, 50), sole = C(44, 38, 30),
    }),
    neon = patterned(neon, {
        mask = C(18, 18, 26), accent = C(0, 236, 255), cord = C(0, 236, 255),
        shoe = C(28, 24, 44), sole = C(0, 236, 255), eyes = C(40, 150, 190),
    }),
    ["galaxie-skin"] = patterned(cosmic, {
        mask = C(40, 18, 110), accent = C(70, 220, 255), cord = C(70, 220, 255),
        shoe = C(60, 30, 150), sole = C(70, 220, 255), hair = C(84, 40, 140), eyes = C(110, 70, 200),
    }),
    glace = patterned(frost, {
        mask = C(40, 120, 220), accent = C(150, 226, 255), cord = C(150, 226, 255),
        shoe = C(214, 240, 255), sole = C(40, 120, 220), hair = C(206, 226, 240), eyes = C(60, 150, 230),
    }),
    dragon = patterned(dragon, {
        mask = C(40, 8, 12), accent = C(246, 180, 50), cord = C(246, 180, 50),
        shoe = C(90, 10, 16), sole = C(246, 180, 50), eyes = C(190, 110, 20),
    }),
    renard = patterned(fox, {
        gear = "ears", gearColor = C(232, 112, 30), gearTip = C(60, 34, 26),
        mask = C(58, 32, 26), accent = C(248, 240, 228), cord = C(248, 240, 228),
        shoe = C(66, 38, 28), sole = C(248, 240, 228), hair = C(120, 56, 22), eyes = C(64, 150, 70),
    }),
    aviateur = patterned(leather, {
        gear = "goggles", gearColor = C(206, 156, 72), gearTip = C(70, 200, 226), strap = C(66, 42, 30),
        mask = C(168, 34, 34), accent = C(240, 226, 198), cord = C(240, 226, 198),
        shoe = C(88, 52, 32), sole = C(226, 206, 170), hair = C(70, 42, 26), eyes = C(104, 66, 34),
    }),
    lagon = patterned(lagoon, {
        locks = C(40, 214, 200), hair = C(24, 26, 40), skin = C(112, 68, 46),
        mask = C(18, 34, 60), accent = C(40, 214, 200), cord = C(236, 250, 248),
        shoe = C(20, 44, 84), sole = C(120, 240, 226), eyes = C(30, 176, 170),
    }),
    volcan = patterned(volcano, {
        gear = "horns", gearColor = C(52, 40, 42), gearTip = C(255, 140, 34),
        mask = C(26, 20, 22), accent = C(255, 112, 20), cord = C(255, 170, 60), skin = C(122, 64, 46),
        shoe = C(48, 40, 44), sole = C(255, 112, 20), hair = C(30, 20, 20), eyes = C(255, 132, 20), strap = C(40, 32, 34),
    }),
    -- tout blanc et lumineux, couronne dessinee au trait (voir Aura pour le halo, les flocons et le ruban)
    lumineux = skin({
        gear = "crown", gearColor = C(250, 252, 255), gearTip = C(18, 16, 26), material = Enum.Material.Neon, aura = true, cape = "lumiere",
        skin = C(255, 255, 255), hair = C(206, 224, 240), eyes = C(40, 190, 255), mask = C(246, 250, 255),
        top = C(250, 252, 255), topDark = C(222, 232, 244), yoke = C(246, 250, 255), accent = C(236, 244, 252), trim = C(232, 240, 250), strap = C(232, 240, 250),
        glove = C(252, 253, 255), cord = C(214, 228, 242), pants = C(248, 251, 255), pantsWorn = C(255, 255, 255), shoe = C(250, 252, 255), sole = C(224, 236, 248),
    }),
    ["or"] = patterned(quilted, {
        skin = C(236, 184, 92), hair = C(176, 116, 24), eyes = C(120, 70, 10),
        mask = C(196, 132, 30), accent = C(255, 240, 180), cord = C(255, 232, 150),
        shoe = C(246, 190, 62), sole = C(255, 240, 180), material = Enum.Material.Metal,
    }),
}

-- ===== Capes =====
-- paint(u, v, x, y) : u de -1 (gauche) a 1 (droite), v de 0 (epaules) a 1 (bas)
local function edge(u, v)
    return math.min((1 - math.abs(u)) * 1.05, (1 - v) * 3) -- distance au bord du tissu, en studs
end

-- Couronne : dessin plein de 1 x 0.8, centre en 0
local function crown(x, y)
    if y < -0.4 or math.abs(x) > 0.5 then
        return -1
    end
    local top
    if y < -0.22 then
        return math.min(y + 0.4, 0.46 - math.abs(x))
    end
    local k = math.abs(x)
    if k < 0.25 then
        top = 0.42 - k * 2
    else
        top = -0.08 + (k - 0.25) * 1.7
    end
    return math.min((top - y) * 0.45, 0.5 - k)
end

local GOLD, GOLD2 = C(255, 200, 66), C(196, 132, 24)

-- Cape a bord lumineux : tissu satine, voile de lumiere douce en travers, halo pres du bord.
-- Le bord lui-meme est un ruban qui brille (voir "glow" dans Body.buildCape).
local function glowing(dark, cloth, light, glow)
    return { lining = dark, trim = glow, glow = glow, paint = function(u, v, x, y)
        local color = cloth:Lerp(dark, smooth(0.1, 1, v))
        local drift = x * 1.5 + y * 0.85 + 1.1 * math.noise(x * 1.3, y * 1.1, 8)
        local veil = smooth(0.55, 1, math.sin(drift * 2.1 + 0.6)) * (0.45 + 0.9 * math.max(0, 0.5 + math.noise(x * 2.4, y * 1.7, 3)))
        color = color:Lerp(light, math.min(0.85, veil))
        color = color:Lerp(glow, 0.8 * smooth(0.82, 1, math.sin(drift * 2.1 + 0.6)) * smooth(0, 0.3, math.noise(x * 3, y * 2.2, 5)))
        color = color:Lerp(glow, 0.9 * smooth(0.42, 0.97, math.noise(x * 11, y * 11, 2))) -- poussiere d'etoiles
        return color:Lerp(light, 0.75 * smooth(0.3, 0.08, edge(u, v)))
    end }
end
Looks.capes = {
    -- va avec le skin Lumineux quand aucune autre cape n'est mise
    lumiere = { material = Enum.Material.Neon, lining = C(190, 206, 230), trim = C(255, 255, 255), glow = C(255, 255, 255), paint = function(_, v, x, y)
        return C(250, 252, 255):Lerp(C(212, 224, 242), 0.55 * v + 0.35 * math.noise(x * 2, y * 1.2, 5))
    end },
    saphir = glowing(C(20, 16, 92), C(48, 50, 190), C(84, 160, 255), C(238, 247, 255)),
    rubis = glowing(C(70, 4, 20), C(178, 14, 42), C(255, 84, 70), C(255, 236, 226)),
    spectre = glowing(C(12, 8, 26), C(46, 24, 92), C(160, 70, 255), C(226, 180, 255)),
    aurore = glowing(C(40, 20, 110), C(10, 110, 120), C(60, 240, 170), C(214, 255, 232)),
    noire = { lining = C(30, 30, 36), trim = C(120, 122, 132), paint = function(u, v)
        return if edge(u, v) < 0.05 then C(70, 71, 80) else C(32, 32, 38)
    end },
    rouge = { lining = C(92, 8, 16), trim = GOLD, paint = function(u, v)
        return if edge(u, v) < 0.05 then C(120, 10, 18) else C(196, 20, 30):Lerp(C(150, 10, 22), v)
    end },
    camo = { lining = C(54, 58, 38), trim = C(170, 132, 72), paint = function(u, v, x, y)
        return if edge(u, v) < 0.05 then C(50, 52, 34) else camo(x, y, 1.7)
    end },
    royale = { lining = C(70, 8, 34), trim = GOLD, paint = function(u, v, x, y)
        local d = edge(u, v)
        if d < 0.24 then -- hermine : fourrure blanche a taches noires
            local column = math.floor(y / 0.3)
            local spot = math.max(math.abs((x / 0.26 + 0.5 * (column % 2)) % 1 - 0.5) * 0.26 / 0.045, math.abs(y / 0.3 % 1 - 0.5) * 0.3 / 0.09)
            return C(24, 22, 26):Lerp(C(244, 240, 230), smooth(0.7, 1.3, spot))
        elseif d < 0.31 then
            return GOLD
        end
        return C(140, 16, 58):Lerp(C(96, 8, 40), v)
    end },
    flammes = { lining = C(70, 16, 8), trim = C(255, 130, 20), paint = function(_, v, x, y)
        local tongue = 0.5 + 0.5 * math.sin(x * 9 + 1.5 * math.sin(y * 3)) + 0.8 * math.noise(x * 3.5, y * 1.6, 4)
        local heat = (v - 0.9) * 1.9 + 0.95 * tongue + 0.25
        local color = C(20, 18, 22):Lerp(C(190, 24, 12), smooth(0.18, 0.34, heat))
        color = color:Lerp(C(255, 116, 14), smooth(0.38, 0.6, heat))
        return color:Lerp(C(255, 226, 84), smooth(0.72, 1, heat))
    end },
    galaxie = { lining = C(30, 14, 80), trim = C(70, 220, 255), paint = function(u, v, x, y)
        return if edge(u, v) < 0.05 then C(70, 220, 255) else galaxy(x, y, 2.3)
    end },
    -- offerte par le createur a ceux qui font des lives et des videos : CC en vert, contour noir
    cc = { lining = C(30, 120, 44), trim = C(60, 230, 80), paint = function(u, v, x, y)
        local d = edge(u, v)
        if d < 0.07 then
            return C(60, 230, 80)
        elseif d < 0.11 then
            return C(14, 10, 20)
        end
        local letter = 1
        for side = -1, 1, 2 do
            local dx, dy = (x - side * 0.36) / 0.95, (y + 1.22) / 1.45
            local ring = math.abs(math.sqrt(dx * dx + dy * dy) - 0.235) - 0.082
            letter = math.min(letter, math.max(ring, math.min(dx, 0.115 - math.abs(dy)))) -- l'ouverture du C
        end
        local cloth = C(128, 58, 236):Lerp(C(54, 20, 130), v)
        return C(70, 240, 90):Lerp(C(14, 10, 20), smooth(-0.012, 0.012, letter)):Lerp(cloth, smooth(0.05, 0.075, letter))
    end },
    -- reservee au createur du jeu : noire, bordee d'or, couronne dans le dos
    createur = { lining = C(226, 164, 42), trim = GOLD, paint = function(u, v, x, y)
        local d = edge(u, v)
        local gold = math.max(smooth(0.13, 0.1, d), smooth(0.19, 0.205, d) * smooth(0.25, 0.235, d))
        gold = math.max(gold, smooth(-0.012, 0.02, crown(x / 1.05, (y + 1.3) / 1.05)))
        -- fines etincelles d'or vers le bas
        gold = math.max(gold, smooth(0.34, 0.5, math.noise(x * 15, y * 15, 6)) * smooth(0.45, 1, v))
        return C(20, 17, 26):Lerp(GOLD:Lerp(GOLD2, 0.5 + 0.5 * math.sin(x * 5 + y * 3)), gold)
    end },
}

return Looks
