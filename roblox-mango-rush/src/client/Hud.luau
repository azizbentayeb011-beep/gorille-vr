--[[
    MANGO RUSH - interface : menu, boutique, classement, score, fin de course
]]
local Hud = {}
Hud.__index = Hud

local C = Color3.fromRGB
local WHITE, MUTED = C(244, 245, 247), C(164, 170, 182)
local PANEL, ROW, INK = C(18, 20, 25), C(36, 39, 47), C(52, 56, 67)
local GOLD, GREEN, CORAL = C(255, 190, 64), C(38, 160, 92), C(214, 60, 52)
local ORANGE, PINK, VIOLET = C(255, 128, 38), C(255, 60, 120), C(130, 64, 255)
local FONT = Enum.Font.GothamBold

local function make(class, props, parent)
    local inst = Instance.new(class)
    for key, value in props do
        inst[key] = value
    end
    inst.Parent = parent
    return inst
end

local function round(parent, radius)
    make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function frame(parent, size, pos, anchor, color, radius)
    local f = make("Frame", {
        Size = size,
        Position = pos,
        AnchorPoint = anchor or Vector2.zero,
        BackgroundColor3 = color or WHITE,
        BackgroundTransparency = if color then 0 else 1,
        BorderSizePixel = 0,
    }, parent)
    if radius then
        round(f, radius)
    end
    return f
end

local function label(parent, text, textSize, size, pos, color, align)
    return make("TextLabel", {
        Text = text,
        TextSize = textSize,
        Size = size,
        Position = pos,
        TextColor3 = color or WHITE,
        TextXAlignment = align or Enum.TextXAlignment.Center,
        Font = FONT,
        BackgroundTransparency = 1,
    }, parent)
end

local function button(parent, text, textSize, size, pos, color, onClick)
    local b = make("TextButton", {
        Text = text,
        TextSize = textSize,
        Size = size,
        Position = pos,
        TextColor3 = WHITE,
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        Font = FONT,
    }, parent)
    round(b, 8)
    b.Activated:Connect(onClick)
    return b
end

function Hud.format(n)
    local text = tostring(math.floor(n))
    local result = text:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    return result
end

local function gradient(parent, from, to, rotation)
    make("UIGradient", { Color = ColorSequence.new(from, to), Rotation = rotation or 0 }, parent)
end

-- actions : play, menu, pause, resume, buy(id), leaderboard() -> liste
function Hud.new(playerGui, config, actions)
    local self = setmetatable({}, Hud)
    self.cfg, self.actions = config, actions
    self.gui = make("ScreenGui", { Name = "MangoHud", ResetOnSpawn = false, IgnoreGuiInset = false }, playerGui)
    self.scales = {}
    self.screens = {}
    self:buildRun()
    self:buildMenu()
    self:buildShop()
    self:buildBoard()
    self:buildOver()
    self:buildPause()

    local function resize()
        local size = self.gui.AbsoluteSize
        for _, scale in self.scales do
            scale.Scale = math.clamp(math.min(size.X / 560, size.Y / 560), 0.5, 1.4)
        end
    end
    self.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    return self
end

function Hud:scaled(f)
    table.insert(self.scales, make("UIScale", {}, f))
    return f
end

function Hud:panel(name, title, height)
    local f = self:scaled(frame(self.gui, UDim2.fromOffset(500, height), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), PANEL, 14))
    f.BackgroundTransparency = 0.06
    make("UIStroke", { Thickness = 1, Color = INK }, f)
    label(f, title, 30, UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 14))
    self.screens[name] = f
    return f
end

-- ===== Pendant la course =====
function Hud:buildRun()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.run = root

    local top = self:scaled(frame(root, UDim2.fromOffset(230, 92), UDim2.new(1, -14, 0, 14), Vector2.new(1, 0), PANEL, 10))
    top.BackgroundTransparency = 0.3
    self.score = label(top, "0", 38, UDim2.new(1, -36, 0, 46), UDim2.fromOffset(18, 4), WHITE, Enum.TextXAlignment.Right)
    self.coins = label(top, "💰 0", 26, UDim2.new(1, -36, 0, 34), UDim2.fromOffset(18, 50), GOLD, Enum.TextXAlignment.Right)

    local left = self:scaled(frame(root, UDim2.fromOffset(64, 64), UDim2.fromOffset(14, 14)))
    button(left, "II", 30, UDim2.fromScale(1, 1), UDim2.new(), INK, self.actions.pause)

    self.boardButton = self:scaled(frame(root, UDim2.fromOffset(120, 64), UDim2.new(0, 14, 1, -14), Vector2.new(0, 1)))
    self.boardText = button(self.boardButton, "🛹 0", 30, UDim2.fromScale(1, 1), UDim2.new(), CORAL, self.actions.board)

    local list = self:scaled(frame(root, UDim2.fromOffset(230, 220), UDim2.new(1, -14, 1, -14), Vector2.new(1, 1)))
    make("UIListLayout", { Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom }, list)
    self.bars = {}
    local function bar(id, icon, total)
        local row = frame(list, UDim2.new(1, 0, 0, 38), UDim2.new(), nil, PANEL, 8)
        row.BackgroundTransparency = 0.3
        label(row, icon, 24, UDim2.fromOffset(40, 38), UDim2.new(), WHITE)
        local track = frame(row, UDim2.new(1, -56, 0, 14), UDim2.fromOffset(44, 12), nil, INK, 7)
        local fill = frame(track, UDim2.fromScale(1, 1), UDim2.new(), nil, GOLD, 7)
        row.Visible = false
        self.bars[id] = { row = row, fill = fill, total = total }
    end
    bar("board", "🛹", self.cfg.BOARD_TIME)
    for _, power in self.cfg.POWERS do
        bar(power.Id, power.Icon, power.Base)
    end

    self.toast = self:scaled(frame(root, UDim2.fromOffset(540, 60), UDim2.fromScale(0.5, 0.2), Vector2.new(0.5, 0.5)))
    self.toastText = label(self.toast, "", 32, UDim2.fromScale(1, 1), UDim2.new(), WHITE)
    make("UIStroke", { Thickness = 2, Color = PANEL }, self.toastText)
    self.toastLeft = 0
end

function Hud:say(text, seconds)
    self.toastText.Text = text
    self.toastLeft = seconds or 1.5
end

function Hud:updateRun(dt, sim)
    self.score.Text = Hud.format(sim.score)
    self.score.TextColor3 = if sim.powers.double > 0 then C(150, 200, 255) else WHITE
    self.coins.Text = "💰 " .. Hud.format(sim.coins)
    self.boardText.Text = "🛹 " .. sim.boards
    self.boardButton.Visible = sim.boards > 0 and sim.board <= 0
    for id, bar in self.bars do
        local left = if id == "board" then sim.board else sim.powers[id]
        local total = if id == "board" then bar.total else sim.durations[id]
        bar.row.Visible = left > 0
        bar.fill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
    end
    self.toastLeft -= dt
    self.toast.Visible = self.toastLeft > 0
end

-- ===== Menus =====
function Hud:buildMenu()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.menu = root
    local title = self:scaled(frame(root, UDim2.fromOffset(540, 130), UDim2.new(0.5, 0, 0, 20), Vector2.new(0.5, 0)))
    local name = label(title, "MANGO RUSH", 70, UDim2.new(1, 0, 0, 84), UDim2.new(), WHITE)
    name.Font = Enum.Font.GothamBlack
    name.Rotation = -3
    gradient(name, C(255, 206, 84), PINK, 90)
    make("UIStroke", { Thickness = 2, Color = PANEL }, name)
    self.wallet = label(title, "", 26, UDim2.new(1, 0, 0, 36), UDim2.fromOffset(0, 88), WHITE)
    make("UIStroke", { Thickness = 1.5, Color = PANEL }, self.wallet)

    local bottom = self:scaled(frame(root, UDim2.fromOffset(460, 176), UDim2.new(0.5, 0, 1, -20), Vector2.new(0.5, 1)))
    local start = button(bottom, "JOUER", 44, UDim2.fromOffset(460, 84), UDim2.new(), WHITE, self.actions.play)
    gradient(start, ORANGE, PINK)
    button(bottom, "Boutique", 28, UDim2.fromOffset(224, 60), UDim2.fromOffset(0, 96), VIOLET, function()
        self:show("shop")
    end)
    button(bottom, "Classement", 28, UDim2.fromOffset(224, 60), UDim2.fromOffset(236, 96), INK, function()
        self:show("board")
        self:loadBoard()
    end)
end

function Hud:buildShop()
    local f = self:panel("shop", "Boutique", 530)
    self.shopCoins = label(f, "", 26, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 62), GOLD)
    self.shopRows = {}
    local function row(i, id, icon, name, desc)
        local r = frame(f, UDim2.fromOffset(460, 62), UDim2.fromOffset(20, 100 + (i - 1) * 68), nil, ROW, 10)
        label(r, icon, 32, UDim2.fromOffset(56, 62), UDim2.new())
        label(r, name, 22, UDim2.fromOffset(250, 28), UDim2.fromOffset(60, 6), WHITE, Enum.TextXAlignment.Left)
        local info = label(r, desc, 16, UDim2.fromOffset(250, 20), UDim2.fromOffset(60, 34), MUTED, Enum.TextXAlignment.Left)
        local b = button(r, "", 22, UDim2.fromOffset(124, 46), UDim2.fromOffset(328, 8), GREEN, function()
            self.actions.buy(id)
        end)
        self.shopRows[id] = { button = b, info = info, desc = desc }
    end
    for i, power in self.cfg.POWERS do
        row(i, power.Id, power.Icon, power.Name, power.Desc)
    end
    row(#self.cfg.POWERS + 1, "board", "🛹", "Skate", "Te sauve d'un choc")
    button(f, "Retour", 24, UDim2.fromOffset(460, 50), UDim2.fromOffset(20, 464), INK, function()
        self:show("menu")
    end)
end

function Hud:buildBoard()
    local f = self:panel("board", "Classement mondial", 530)
    self.boardLines = {}
    for i = 1, 10 do
        local y = 74 + (i - 1) * 37
        local name = label(f, "", 22, UDim2.fromOffset(300, 34), UDim2.fromOffset(34, y), WHITE, Enum.TextXAlignment.Left)
        name.TextTruncate = Enum.TextTruncate.AtEnd
        local score = label(f, "", 22, UDim2.fromOffset(130, 34), UDim2.fromOffset(336, y), GOLD, Enum.TextXAlignment.Right)
        self.boardLines[i] = { name = name, score = score }
    end
    button(f, "Retour", 24, UDim2.fromOffset(460, 50), UDim2.fromOffset(20, 464), INK, function()
        self:show("menu")
    end)
end

function Hud:loadBoard()
    self.boardLines[1].name.Text = "Chargement..."
    local list = self.actions.leaderboard()
    for i, line in self.boardLines do
        local entry = list[i]
        line.name.Text = if entry then `{i}. {entry.Name}` elseif i == 1 then "Pas encore de score" else ""
        line.score.Text = if entry then Hud.format(entry.Score) else ""
    end
end

function Hud:buildOver()
    local f = self:panel("over", "Attrapé !", 340)
    self.overScore = label(f, "", 58, UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 74), CORAL)
    self.overInfo = label(f, "", 26, UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 144))
    self.overRecord = label(f, "", 26, UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 182), GREEN)
    button(f, "Rejouer", 32, UDim2.fromOffset(280, 72), UDim2.fromOffset(20, 244), GREEN, self.actions.play)
    button(f, "Menu", 28, UDim2.fromOffset(168, 72), UDim2.fromOffset(312, 244), INK, self.actions.menu)
end

function Hud:buildPause()
    local f = self:panel("pause", "Pause", 180)
    button(f, "Continuer", 30, UDim2.fromOffset(280, 72), UDim2.fromOffset(20, 84), GREEN, self.actions.resume)
    button(f, "Abandonner", 24, UDim2.fromOffset(168, 72), UDim2.fromOffset(312, 84), CORAL, self.actions.quit)
end

function Hud:show(name)
    for id, screen in self.screens do
        screen.Visible = id == name or (id == "run" and (name == "pause"))
    end
end

function Hud:showOver(sim)
    self.overScore.Text = Hud.format(sim.score)
    self.overInfo.Text = "💰 +" .. Hud.format(sim.coins)
    self.overRecord.Text = ""
    self:show("over")
end

function Hud:setRecord(isRecord, best)
    self.overRecord.Text = if isRecord then "Nouveau record !" else "Record : " .. Hud.format(best)
end

function Hud:setState(data)
    self.wallet.Text = `💰 {Hud.format(data.Coins)}     Record : {Hud.format(data.Best)}`
    self.shopCoins.Text = "💰 " .. Hud.format(data.Coins)
    local function setRow(id, price, info)
        local row = self.shopRows[id]
        row.info.Text = info
        row.button.Text = if price then "💰 " .. Hud.format(price) else "MAX"
        row.button.BackgroundColor3 = if price and data.Coins >= price then GREEN else INK
    end
    for _, power in self.cfg.POWERS do
        local level = data.Levels[power.Id]
        local price = if level < self.cfg.MAX_LEVEL then self.cfg.upgradePrice(power, level) else nil
        setRow(power.Id, price, `{power.Desc} · niv. {level}/{self.cfg.MAX_LEVEL}`)
    end
    setRow("board", self.cfg.BOARD_PRICE, `Te sauve d'un choc · tu en as {data.Boards}`)
end

return Hud
