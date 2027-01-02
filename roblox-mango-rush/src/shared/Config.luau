--[[
    MANGO RUSH - reglages
    Tout ce que tu peux changer facilement est ici.
    Distances en studs, durees en secondes.
]]
local Config = {}

-- Piste
Config.LANE_WIDTH = 9
Config.VIEW = 450 -- distance generee devant le joueur

-- Vitesse
Config.START_SPEED = 45
Config.MAX_SPEED = 110 -- jamais plus de 165 : on traverserait les barrieres
Config.ACCEL = 0.8 -- vitesse gagnee chaque seconde

-- Sons : les fichiers du dossier "sons" une fois envoyes sur ton compte Roblox.
-- Mets leurs numeros ici (exemple : steps = { 123, 456 }), ou pose simplement les sons dans SoundService
-- avec leur nom d'origine (piece, pas1...). Vide = sons de base de Roblox.
Config.SOUND_IDS = { steps = {}, roof = {}, jump = {}, land = {}, roll = {}, coin = {} }

-- Modes de jeu : chacun remplace quelques reglages. Seul le premier compte pour le classement.
-- BARRIERS, HURDLES : obstacles du couloir sur (part cumulee) ; WALL : part des couloirs remplis de pieces ;
-- DENSE : rangees de pieces plus longues, murs plus serres et plus hauts
-- HARD : part des obstacles difficiles au depart (murs de barrieres, doubles barrieres) ; elle monte avec la distance
Config.BARRIERS, Config.HURDLES, Config.HARD = 0.4, 0.8, 0.2
Config.FIGURES = 0.22 -- part des figures au debut (elle monte avec la distance) : plusieurs rangees d'obstacles a la suite (voir Sim.generateFigure)
Config.MODES = {
    { Id = "normal", Name = "Normal", Info = "De plus en plus vite" },
    { Id = "lave", Name = "Sol en lave", Info = "Reste sur les trains !", LAVA = true, MAX_SPEED = 95, ACCEL = 0.7 },
    { Id = "blitz", Name = "Blitz", Info = "Très vite dès le départ", START_SPEED = 65, MAX_SPEED = 130, ACCEL = 1, HARD = 0.3 },
    { Id = "impossible", Name = "Impossible", Info = "À fond, des pièces partout", START_SPEED = 85, MAX_SPEED = 140, ACCEL = 1, HARD = 0.25, FIGURES = 0.08, BARRIERS = 0.3, HURDLES = 1, WALL = 1, DENSE = true },
}

-- Mouvements
Config.LANE_CHANGE_SPEED = 64
Config.GRAVITY = 122
Config.JUMP = 46 -- pas plus : on monterait sur un train sans rampe
Config.ROLL_TIME = 0.6

-- Apres un choc, les bords sont rouges : un autre choc pendant ce temps fait perdre
Config.DANGER_TIME = 4

-- Tailles des obstacles
Config.TRAIN_HEIGHT = 11
Config.LAVA_LEVEL = 0.6 -- mode Sol en lave : hauteur de la lave
Config.LAVA_BOUNCES = 2 -- rebonds offerts avant de perdre
Config.LAVA_JUMP = 61 -- assez haut pour remonter sur un train
Config.CAR_LENGTH = 40
Config.RAMP_LENGTH = 16
Config.LOW_TOP = 3.5
Config.HIGH_BOTTOM = 3.2
Config.HIGH_TOP = 6.4 -- assez bas pour sauter par-dessus
Config.BARRIER_LENGTH = 1.4 -- fine (pas moins : a pleine vitesse on passerait a travers)

Config.CREATOR_NAME = "Noxey" -- affiche quand le createur offre quelque chose

-- Accessoires de la boutique. Colors : couleurs du dessin dans la boutique.
Config.CAPES = {
    { Id = "createur", Name = "Cape Creator", Price = 0, Creator = true, Colors = { "#18141e", "#ffc43c" } },
    { Id = "cc", Name = "Cape CC", Short = "CC", Price = 0, Gift = true, Colors = { "#3ce650", "#5a28be" } }, -- seulement offerte par le createur
    { Id = "noire", Name = "Cape noire", Price = 300, Colors = { "#2c2c32", "#101014" } },
    { Id = "rouge", Name = "Cape rouge", Price = 300, Colors = { "#c81a22", "#6e0812" } },
    { Id = "camo", Name = "Cape camo", Price = 600, Colors = { "#70744a", "#343a24" } },
    { Id = "royale", Name = "Cape royale", Price = 900, Colors = { "#7a143c", "#f0ece2" } },
    { Id = "flammes", Name = "Cape en feu", Price = 1200, Colors = { "#1e0e0e", "#ff8214" } },
    { Id = "saphir", Name = "Cape saphir", Price = 1500, Colors = { "#3032be", "#eef7ff" } },
    { Id = "rubis", Name = "Cape rubis", Price = 1500, Colors = { "#b20e2a", "#ffece2" } },
    { Id = "spectre", Name = "Cape spectre", Price = 1800, Colors = { "#2e185c", "#e2b4ff" } },
    { Id = "galaxie", Name = "Cape galaxie", Price = 2000, Colors = { "#181450", "#be46d2" } },
    { Id = "aurore", Name = "Cape aurore", Price = 2500, Colors = { "#0a6e78", "#d6ffe8" } },
}
Config.SKINS = {
    { Id = "ninja", Name = "Ninja", Price = 0, Colors = { "#28282e", "#141418" } },
    { Id = "street", Name = "Capuche rouge", Price = 400, Colors = { "#d61a18", "#e2e2e6" } },
    { Id = "casual", Name = "Teddy", Price = 500, Colors = { "#1c2c60", "#eee4cc" } },
    { Id = "soldat", Name = "Soldat", Price = 800, Colors = { "#70744a", "#343a24" } },
    { Id = "renard", Name = "Renard", Price = 1000, Colors = { "#e8701e", "#f6eee2" } },
    { Id = "neon", Name = "Néon", Price = 1200, Colors = { "#00ecff", "#ff2eaa" } },
    { Id = "aviateur", Name = "Aviateur", Price = 1300, Colors = { "#8c5836", "#f0e2c6" } },
    { Id = "galaxie-skin", Name = "Galaxie", Price = 1500, Colors = { "#301e82", "#c850d2" } },
    { Id = "lagon", Name = "Lagon", Price = 1600, Colors = { "#28d6c8", "#102c54" } },
    { Id = "glace", Name = "Glace", Price = 1800, Colors = { "#f0faff", "#185cc8" } },
    { Id = "volcan", Name = "Volcan", Price = 2200, Colors = { "#ff7014", "#2c262a" } },
    { Id = "dragon", Name = "Dragon", Price = 2500, Colors = { "#e8301e", "#f6b432" } },
    { Id = "lumineux", Name = "Lumineux", Price = 3500, Colors = { "#ffffff", "#7df0ff" } },
    { Id = "or", Name = "Tout en or", Price = 3000, Colors = { "#ffd65a", "#be7c14" } },
}

-- Vendre aussi un skin (ou une cape) contre des Robux : cree un "Pass" sur la page du jeu dans
-- le tableau de bord Roblox, choisis son prix la-bas, puis mets son numero ici a la place du 0.
-- 0 : pas de bouton Robux, l'objet s'achete seulement avec les pieces du jeu.
Config.PASSES = {
    street = 0, casual = 0, soldat = 0, renard = 0, neon = 0, aviateur = 0,
    ["galaxie-skin"] = 0, lagon = 0, glace = 0, volcan = 0, dragon = 0, ["or"] = 0, lumineux = 0,
}

-- Numero du Pass d'un objet, ou nil
function Config.pass(id)
    local number = Config.PASSES[id]
    return if number and number > 0 then number else nil
end

-- Rarete selon le prix : nom et couleur dans la boutique
function Config.rarity(item)
    if item.Creator then
        return "Unique", "#ff4c8c"
    elseif item.Gift then
        return "Vidéaste", "#22c24a"
    elseif item.Price >= 1800 then
        return "Légendaire", "#ffa81e"
    elseif item.Price >= 900 then
        return "Épique", "#b04cff"
    elseif item.Price >= 400 then
        return "Rare", "#2c9cff"
    end
    return "Commun", "#8c94ac"
end

-- Cherche un accessoire : renvoie l'objet et son type ("Cape" ou "Skin")
function Config.item(id)
    for kind, list in { Cape = Config.CAPES, Skin = Config.SKINS } do
        for _, item in list do
            if item.Id == id then
                return item, kind
            end
        end
    end
    return nil
end

-- Un accessoire est a toi si tu l'as achete ou si le createur te l'a offert
-- Reglages d'un mode ; un identifiant inconnu donne le mode normal
for _, mode in Config.MODES do
    setmetatable(mode, { __index = Config })
end
function Config.mode(id)
    for _, mode in Config.MODES do
        if mode.Id == id then
            return mode
        end
    end
    return Config.MODES[1]
end

-- Record du joueur dans un mode, en centiemes
function Config.best(data, id)
    return if id == "normal" then data.BestTime else data.Best and data.Best[id] or 0
end

function Config.owns(data, id)
    return id ~= nil and ((data.Owned ~= nil and data.Owned[id] == true) or (data.Gifts ~= nil and data.Gifts[id] == true)
        or (data.Passes ~= nil and data.Passes[id] == true))
end

-- Le but : esquiver les pieces. Le temps tenu rapporte de quoi acheter en boutique.
Config.COINS_PER_SECOND = 5

-- Temps en centiemes de seconde -> "1:05.32"
function Config.formatTime(hundredths)
    hundredths = math.floor(hundredths)
    return string.format("%d:%02d.%02d", hundredths // 6000, hundredths // 100 % 60, hundredths % 100)
end

return Config
