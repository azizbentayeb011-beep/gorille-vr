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

-- Applique un motif aux tissus gris ; les details colores restent
local function printed(pattern)
    return function(p, base)
        local low, high = math.min(base.R, base.G, base.B), math.max(base.R, base.G, base.B)
        if high - low > 0.08 then
            return base
        end
        return shade(pattern(p.X, p.Y, p.Z), high * 2)
    end
end

-- ===== Skins =====
-- un gamin de dessin anime : grosse tete ronde, grands yeux, petites jambes,
-- sweat oversize, grosses baskets, capuche et casque. Tous les skins ont la meme forme.
local BASE = {
    cartoon = true, handSize = 1.35,
    -- longueur des membres par rapport a un adulte (voir Human)
    long = { spine = 0.82, arm = 0.84, fore = 0.84, thigh = 0.74, shin = 0.74 },
    scale = 0.72, girth = 1.2, shoulders = 1.1, headSize = 1.85, young = true, hood = true, cargo = true,
    topWide = 1.14, pantsWide = 1.08, shoeSize = 1.45,
    skin = C(208, 156, 124), hair = C(40, 28, 22), eyes = C(112, 66, 30),
    -- tenue full noir : seuls de petits ecarts de noir dessinent les details
    top = C(24, 24, 28), topDark = C(13, 13, 16), yoke = C(15, 15, 18), accent = C(58, 59, 67),
    metal = C(62, 64, 72), cord = C(50, 51, 58), ring = C(150, 154, 166), star = C(150, 154, 166),
    pants = C(20, 20, 24), pantsWorn = C(34, 35, 40),
    shoe = C(22, 22, 25), sole = C(40, 41, 47),
}

local function skin(changes)
    return setmetatable(changes, { __index = BASE })
end

Looks.skins = {
    ninja = BASE,
    street = skin({
        top = C(176, 22, 30), topDark = C(26, 26, 30), yoke = C(24, 24, 28), accent = C(236, 236, 240), star = C(236, 236, 240),
        metal = C(200, 30, 38), ring = C(200, 30, 38), cord = C(236, 236, 240),
        shoe = C(176, 22, 30), sole = C(238, 238, 242),
    }),
    casual = skin({
        top = C(176, 179, 186), topDark = C(132, 135, 143), yoke = C(228, 229, 234), accent = C(36, 110, 214), star = C(36, 110, 214),
        hair = C(92, 56, 30), metal = C(230, 232, 238), ring = C(230, 232, 238), cord = C(240, 240, 244),
        pants = C(48, 70, 114), pantsWorn = C(112, 140, 186), shoe = C(234, 235, 240), sole = C(200, 202, 208),
    }),
    soldat = skin({
        top = C(128, 128, 128), topDark = C(96, 96, 96), yoke = C(112, 112, 112), accent = C(170, 132, 72), star = C(170, 132, 72),
        metal = C(92, 98, 62), ring = C(92, 98, 62), cord = C(170, 132, 72),
        pants = C(122, 122, 122), pantsWorn = C(140, 140, 140), shoe = C(104, 80, 50), sole = C(44, 38, 30),
        paint = printed(camo),
    }),
    ["galaxie-skin"] = skin({
        top = C(128, 128, 128), topDark = C(84, 84, 84), yoke = C(100, 100, 100), accent = C(70, 220, 255), star = C(70, 220, 255),
        metal = C(232, 70, 190), ring = C(232, 70, 190), cord = C(70, 220, 255),
        pants = C(104, 104, 104), pantsWorn = C(128, 128, 128), shoe = C(60, 30, 150), sole = C(70, 220, 255), hair = C(120, 50, 190),
        paint = printed(galaxy),
    }),
    ["or"] = skin({
        skin = C(232, 176, 70), hair = C(190, 130, 30), eyes = C(120, 70, 10),
        top = C(246, 190, 62), topDark = C(186, 126, 26), yoke = C(214, 152, 38), accent = C(255, 232, 150), star = C(255, 232, 150),
        metal = C(255, 232, 150), ring = C(255, 232, 150), cord = C(255, 232, 150),
        pants = C(226, 166, 46), pantsWorn = C(255, 214, 104), shoe = C(246, 190, 62), sole = C(255, 232, 150),
        material = Enum.Material.Metal,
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
Looks.capes = {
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
