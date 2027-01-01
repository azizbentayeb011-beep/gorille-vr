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
