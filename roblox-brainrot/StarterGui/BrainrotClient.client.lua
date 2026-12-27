--[[
    BRAINROT CLICKER - cote client (l'ecran du jeu)
    A mettre dans : StarterGui  (type : LocalScript)
    Il construit tout l'ecran et gere les clics.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local folder       = ReplicatedStorage:WaitForChild("Brainrot")
local clickEvent   = folder:WaitForChild("Click")
local buyEvent     = folder:WaitForChild("Buy")
local rebirthEvent = folder:WaitForChild("Rebirth")
local updateEvent  = folder:WaitForChild("Update")
local getShop      = folder:WaitForChild("GetShop")
local getState     = folder:WaitForChild("GetState")

local SHOP = getShop:InvokeServer()

local state = { Coins = 0, PerSec = 0, Owned = {}, Rebirths = 0, RebirthCost = 0, ClickValue = 1 }

-- ===== Outils =====
local function abbrev(n)
    local units = { "", "K", "M", "B", "T", "Qa", "Qi" }
    local i = 1
    while n >= 1000 and i < #units do
        n = n / 1000
        i += 1
    end
    if i == 1 then
        return string.format("%d", n)
    end
    return string.format("%.2f", n) .. units[i]
end

local function costOf(item, owned)
    return math.floor(item.Price * (1.15 ^ owned))
end

local function corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or 12)
    c.Parent = parent
    return c
end

-- ===== Construction de l'ecran =====
local gui = Instance.new("ScreenGui")
gui.Name = "BrainrotUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

-- Bandeau du haut : pieces + pieces/sec
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(0.5, 0, 0, 90)
topBar.Position = UDim2.new(0.25, 0, 0, 12)
topBar.BackgroundColor3 = Color3.fromRGB(20, 18, 34)
topBar.BackgroundTransparency = 0.1
topBar.Parent = gui
corner(topBar, 16)

local coinsLabel = Instance.new("TextLabel")
coinsLabel.Size = UDim2.new(1, 0, 0.6, 0)
coinsLabel.BackgroundTransparency = 1
coinsLabel.Font = Enum.Font.FredokaOne
coinsLabel.TextColor3 = Color3.fromRGB(255, 221, 90)
coinsLabel.TextScaled = true
coinsLabel.Text = "0 pieces"
coinsLabel.Parent = topBar

local perSecLabel = Instance.new("TextLabel")
perSecLabel.Size = UDim2.new(1, 0, 0.4, 0)
perSecLabel.Position = UDim2.new(0, 0, 0.6, 0)
perSecLabel.BackgroundTransparency = 1
perSecLabel.Font = Enum.Font.GothamBold
perSecLabel.TextColor3 = Color3.fromRGB(150, 255, 170)
perSecLabel.TextScaled = true
perSecLabel.Text = "+0/s"
perSecLabel.Parent = topBar

-- Gros bouton a taper
local tapButton = Instance.new("TextButton")
tapButton.Size = UDim2.new(0, 300, 0, 300)
tapButton.Position = UDim2.new(0.5, -150, 1, -360)
tapButton.AnchorPoint = Vector2.new(0, 0)
tapButton.BackgroundColor3 = Color3.fromRGB(90, 130, 255)
tapButton.Font = Enum.Font.FredokaOne
tapButton.TextColor3 = Color3.fromRGB(255, 255, 255)
tapButton.TextScaled = true
tapButton.Text = "TAPE\nLE BRAINROT !"
tapButton.AutoButtonColor = true
tapButton.Parent = gui
corner(tapButton, 150)

-- Bouton Rebirth (en bas a gauche)
local rebirthButton = Instance.new("TextButton")
rebirthButton.Size = UDim2.new(0, 230, 0, 80)
rebirthButton.Position = UDim2.new(0, 16, 1, -96)
rebirthButton.BackgroundColor3 = Color3.fromRGB(150, 70, 220)
rebirthButton.Font = Enum.Font.GothamBold
rebirthButton.TextColor3 = Color3.fromRGB(255, 255, 255)
rebirthButton.TextScaled = true
rebirthButton.Text = "REBIRTH"
rebirthButton.Parent = gui
corner(rebirthButton, 14)

-- Boutique (a droite)
local shopFrame = Instance.new("Frame")
shopFrame.Size = UDim2.new(0, 300, 0.78, 0)
shopFrame.Position = UDim2.new(1, -312, 0, 110)
shopFrame.BackgroundColor3 = Color3.fromRGB(20, 18, 34)
shopFrame.BackgroundTransparency = 0.1
shopFrame.Parent = gui
corner(shopFrame, 16)

local shopTitle = Instance.new("TextLabel")
shopTitle.Size = UDim2.new(1, 0, 0, 44)
shopTitle.BackgroundTransparency = 1
shopTitle.Font = Enum.Font.FredokaOne
shopTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
shopTitle.TextScaled = true
shopTitle.Text = "BOUTIQUE"
shopTitle.Parent = shopFrame

local shopList = Instance.new("ScrollingFrame")
shopList.Size = UDim2.new(1, -12, 1, -52)
shopList.Position = UDim2.new(0, 6, 0, 48)
shopList.BackgroundTransparency = 1
shopList.BorderSizePixel = 0
shopList.ScrollBarThickness = 6
shopList.CanvasSize = UDim2.new(0, 0, 0, 0)
shopList.AutomaticCanvasSize = Enum.AutomaticSize.Y
shopList.Parent = shopFrame

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = shopList

-- une ligne par brainrot
local rows = {}
for index, item in ipairs(SHOP) do
    local row = Instance.new("TextButton")
    row.Size = UDim2.new(1, 0, 0, 72)
    row.LayoutOrder = index
    row.BackgroundColor3 = Color3.fromRGB(38, 34, 60)
    row.Font = Enum.Font.GothamBold
    row.TextColor3 = Color3.fromRGB(255, 255, 255)
    row.TextSize = 16
    row.TextXAlignment = Enum.TextXAlignment.Left
    row.Text = "  " .. item.Name
    row.Parent = shopList
    corner(row, 10)

    row.Activated:Connect(function()
        buyEvent:FireServer(item.Id)
    end)

    rows[item.Id] = row
end

-- ===== Rafraichissement de l'affichage =====
local function refresh()
    coinsLabel.Text = abbrev(state.Coins) .. " pieces"
    perSecLabel.Text = "+" .. abbrev(state.PerSec) .. "/s"
    tapButton.Text = "TAPE !\n+" .. abbrev(state.ClickValue)

    for _, item in ipairs(SHOP) do
        local owned = state.Owned[item.Id] or 0
        local cost = costOf(item, owned)
        local row = rows[item.Id]
        row.Text = string.format("  %s  (x%d)\n  +%s/s   Prix: %s",
            item.Name, owned, abbrev(item.Income), abbrev(cost))
        if state.Coins >= cost then
            row.BackgroundColor3 = Color3.fromRGB(45, 85, 60)   -- vert : achetable
        else
            row.BackgroundColor3 = Color3.fromRGB(38, 34, 60)   -- gris : trop cher
        end
    end

    local mult = 1 + 0.25 * state.Rebirths
    rebirthButton.Text = string.format("REBIRTH (x%.2f)\nPrix: %s", mult, abbrev(state.RebirthCost))
    if state.Coins >= state.RebirthCost then
        rebirthButton.BackgroundColor3 = Color3.fromRGB(180, 90, 255)
    else
        rebirthButton.BackgroundColor3 = Color3.fromRGB(80, 55, 110)
    end
end

-- ===== Entrees =====
tapButton.Activated:Connect(function()
    state.Coins += state.ClickValue   -- affichage immediat (le serveur confirme juste apres)
    coinsLabel.Text = abbrev(state.Coins) .. " pieces"
    clickEvent:FireServer()
end)

rebirthButton.Activated:Connect(function()
    rebirthEvent:FireServer()
end)

updateEvent.OnClientEvent:Connect(function(newState)
    state = newState
    refresh()
end)

-- premier affichage
local ok, snap = pcall(function()
    return getState:InvokeServer()
end)
if ok and snap then
    state = snap
end
refresh()
