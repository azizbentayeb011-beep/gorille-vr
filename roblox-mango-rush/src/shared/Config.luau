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
Config.MAX_SPEED = 110
Config.ACCEL = 0.4 -- vitesse gagnee chaque seconde

-- Sons : les fichiers du dossier "sons" une fois envoyes sur ton compte Roblox.
-- Mets leurs numeros ici (exemple : steps = { 123, 456 }). Vide = sons de base de Roblox.
Config.SOUND_IDS = { steps = {}, roof = {}, jump = {}, land = {}, roll = {}, coin = {} }

-- Mouvements
Config.LANE_CHANGE_SPEED = 64
Config.GRAVITY = 122
Config.JUMP = 43
Config.SUPER_JUMP = 59
Config.ROLL_TIME = 0.6
Config.JET_HEIGHT = 28

-- Tailles des obstacles
Config.TRAIN_HEIGHT = 11
Config.CAR_LENGTH = 40
Config.RAMP_LENGTH = 16
Config.LOW_TOP = 3.5
Config.HIGH_BOTTOM = 3.2
Config.HIGH_TOP = 6 -- assez bas pour sauter par-dessus
Config.BARRIER_LENGTH = 5 -- assez epais pour courir dessus

-- Skate (bouclier)
Config.BOARD_TIME = 30
Config.BOARD_PRICE = 300
Config.START_BOARDS = 3

-- Bonus : duree = base + perLevel * niveau
Config.POWERS = {
    { Id = "repel", Name = "Anti-aimant", Icon = "🧲", Desc = "Repousse les pièces", Base = 8, PerLevel = 2, Price = 250 },
    { Id = "sneakers", Name = "Super baskets", Icon = "👟", Desc = "Saute jusque sur les trains", Base = 8, PerLevel = 2, Price = 250 },
    { Id = "slow", Name = "Ralenti", Icon = "🐌", Desc = "La course ralentit", Base = 6, PerLevel = 1, Price = 250 },
    { Id = "jet", Name = "Jetpack", Icon = "🚀", Desc = "Vole au-dessus des trains", Base = 6, PerLevel = 1, Price = 400 },
}
Config.MAX_LEVEL = 5
Config.SLOW_FACTOR = 0.65 -- vitesse pendant le bonus Ralenti

-- Accessoires de la boutique. Colors : couleurs du dessin dans la boutique.
Config.CAPES = {
    { Id = "createur", Name = "Cape Creator", Price = 0, Creator = true, Colors = { "#18141e", "#ffc43c" } },
    { Id = "cc", Name = "Cape CC", Price = 0, Gift = true, Colors = { "#3ce650", "#5a28be" } }, -- seulement offerte par le createur
    { Id = "noire", Name = "Cape noire", Price = 300, Colors = { "#2c2c32", "#101014" } },
    { Id = "rouge", Name = "Cape rouge", Price = 300, Colors = { "#c81a22", "#6e0812" } },
    { Id = "camo", Name = "Cape camo", Price = 600, Colors = { "#70744a", "#343a24" } },
    { Id = "royale", Name = "Cape royale", Price = 900, Colors = { "#7a143c", "#f0ece2" } },
    { Id = "flammes", Name = "Cape en feu", Price = 1200, Colors = { "#1e0e0e", "#ff8214" } },
    { Id = "galaxie", Name = "Cape galaxie", Price = 2000, Colors = { "#181450", "#be46d2" } },
}
Config.SKINS = {
    { Id = "ninja", Name = "Ninja", Price = 0, Colors = { "#28282e", "#141418" } },
    { Id = "street", Name = "Capuche rouge", Price = 400, Colors = { "#d61a18", "#e2e2e6" } },
    { Id = "casual", Name = "Teddy", Price = 500, Colors = { "#1c2c60", "#eee4cc" } },
    { Id = "soldat", Name = "Soldat", Price = 800, Colors = { "#70744a", "#343a24" } },
    { Id = "neon", Name = "Néon", Price = 1200, Colors = { "#00ecff", "#ff2eaa" } },
    { Id = "galaxie-skin", Name = "Galaxie", Price = 1500, Colors = { "#301e82", "#c850d2" } },
    { Id = "glace", Name = "Glace", Price = 1800, Colors = { "#f0faff", "#185cc8" } },
    { Id = "dragon", Name = "Dragon", Price = 2500, Colors = { "#e8301e", "#f6b432" } },
    { Id = "or", Name = "Tout en or", Price = 3000, Colors = { "#ffd65a", "#be7c14" } },
}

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
function Config.owns(data, id)
    return id ~= nil and ((data.Owned ~= nil and data.Owned[id] == true) or (data.Gifts ~= nil and data.Gifts[id] == true))
end

-- Le but : esquiver les pieces. Le temps tenu rapporte de quoi acheter en boutique.
Config.COINS_PER_SECOND = 5

-- Temps en centiemes de seconde -> "1:05.32"
function Config.formatTime(hundredths)
    hundredths = math.floor(hundredths)
    return string.format("%d:%02d.%02d", hundredths // 6000, hundredths // 100 % 60, hundredths % 100)
end

function Config.upgradePrice(power, level)
    return power.Price * 2 ^ level
end

function Config.duration(power, level)
    return power.Base + power.PerLevel * level
end

return Config
