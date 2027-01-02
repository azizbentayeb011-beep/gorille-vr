--[[
    COIN RUNNER - ecran de chargement
    Affiche tout de suite, avant que le reste du jeu soit telecharge.
    CoinClient fait avancer la barre avec l'attribut "CoinLoading" du joueur (0 a 1).
]]
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local C = Color3.fromRGB
local BLACK = C(14, 10, 20)
local TIPS = { "Évite les pièces le plus longtemps possible !", "Saute par-dessus les barrières", "Dans la lave, reste sur les trains !" }

local function make(class, props, parent)
    local i = Instance.new(class)
    for key, value in props do
        i[key] = value
    end
    i.Parent = parent
    return i
end

local gui = make("ScreenGui", { Name = "CoinLoading", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 100 }, player:WaitForChild("PlayerGui"))
local back = make("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(98, 62, 214), BorderSizePixel = 0 }, gui)
make("UIGradient", { Color = ColorSequence.new(C(255, 255, 255), C(150, 130, 190)), Rotation = 90 }, back)

local function text(words, height, y, color, edge)
    local l = make("TextLabel", {
        Text = words, Font = Enum.Font.LuckiestGuy, TextScaled = true, TextColor3 = color, BackgroundTransparency = 1,
        Size = UDim2.fromScale(0.86, height), Position = UDim2.fromScale(0.5, y), AnchorPoint = Vector2.new(0.5, 0.5),
    }, back)
    make("UIStroke", { Color = BLACK, Thickness = edge }, l)
    return l
end
local title = text("COIN RUNNER", 0.2, 0.4, C(255, 200, 50), 6)
title.Rotation = -3
local tip = text(TIPS[1], 0.045, 0.72, C(255, 255, 255), 2)

local track = make("Frame", { Size = UDim2.new(0.5, 0, 0, 30), Position = UDim2.fromScale(0.5, 0.6), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C(58, 34, 140) }, back)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
make("UIStroke", { Color = BLACK, Thickness = 5 }, track)
local fill = make("Frame", { Size = UDim2.fromScale(0.06, 1), BackgroundColor3 = C(255, 208, 44), BorderSizePixel = 0 }, track)
make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- au bout de 25 secondes, on laisse jouer quoi qu'il arrive
local start, done = os.clock(), 0
while done < 1 and os.clock() - start < 25 do
    done = player:GetAttribute("CoinLoading") or 0
    fill.Size = fill.Size:Lerp(UDim2.fromScale(math.max(0.06, done), 1), 0.25)
    tip.Text = TIPS[math.floor((os.clock() - start) / 2.5) % #TIPS + 1]
    task.wait()
end
fill.Size = UDim2.fromScale(1, 1)
TweenService:Create(back, TweenInfo.new(0.35), { GroupTransparency = 1 }):Play()
task.wait(0.4)
gui:Destroy()
