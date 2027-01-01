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

-- Mouvements
Config.LANE_CHANGE_SPEED = 56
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
Config.HIGH_TOP = 9

-- Skate (bouclier)
Config.BOARD_TIME = 30
Config.BOARD_PRICE = 300
Config.START_BOARDS = 3

-- Bonus : duree = base + perLevel * niveau
Config.POWERS = {
    { Id = "magnet", Name = "Aimant", Icon = "🧲", Desc = "Attire les mangues", Base = 8, PerLevel = 2, Price = 250 },
    { Id = "sneakers", Name = "Super baskets", Icon = "👟", Desc = "Saute jusque sur les trains", Base = 8, PerLevel = 2, Price = 250 },
    { Id = "double", Name = "Score x2", Icon = "✖️", Desc = "Double le score", Base = 10, PerLevel = 2.5, Price = 250 },
    { Id = "jet", Name = "Jetpack", Icon = "🚀", Desc = "Vole au-dessus des trains", Base = 6, PerLevel = 1, Price = 400 },
}
Config.MAX_LEVEL = 5

function Config.upgradePrice(power, level)
    return power.Price * 2 ^ level
end

function Config.duration(power, level)
    return power.Base + power.PerLevel * level
end

return Config
