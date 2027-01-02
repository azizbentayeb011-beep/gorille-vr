--[[
    COIN RUNNER - interface : menu, boutique, classement, minuteur, fin de course
]]
local Preview = require(script.Parent:WaitForChild("Preview"))

local Hud = {}
Hud.__index = Hud

local C = Color3.fromRGB
local BLACK, WHITE = C(14, 10, 20), C(255, 255, 255)
local PANEL, ROW, WELL = C(98, 62, 214), C(128, 92, 240), C(58, 34, 140)
local YELLOW, ORANGE, PINK = C(255, 208, 44), C(255, 138, 30), C(255, 76, 140)
local GREEN, BLUE, RED, GREY = C(70, 208, 82), C(44, 168, 255), C(255, 72, 66), C(150, 146, 172)
local TEXT, BIG = Enum.Font.FredokaOne, Enum.Font.LuckiestGuy
local DEPTH = 9 -- epaisseur des boutons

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

local function outline(parent, thickness)
    make("UIStroke", { Thickness = thickness or 4, Color = BLACK }, parent)
end

local function gradient(parent, from, to, rotation)
    make("UIGradient", { Color = ColorSequence.new(from, to), Rotation = rotation or 90 }, parent)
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

-- Cadre colore avec son contour noir
local function card(parent, size, pos, anchor, color, radius, thickness)
    local f = frame(parent, size, pos, anchor, color, radius)
    outline(f, thickness)
    return f
end

-- Texte avec contour noir
local function label(parent, text, textSize, size, pos, color, align)
    local l = make("TextLabel", {
        Text = text,
        TextSize = textSize,
        Size = size,
        Position = pos,
        TextColor3 = color or WHITE,
        TextXAlignment = align or Enum.TextXAlignment.Center,
        Font = TEXT,
        BackgroundTransparency = 1,
    }, parent)
    outline(l, math.clamp(textSize / 11, 1.5, 5))
    return l
end

-- Reflet de dessin anime sur le haut d'une forme
local function gloss(parent, radius)
    local g = frame(parent, UDim2.new(1, -16, 0.34, 0), UDim2.fromOffset(8, 5), nil, WHITE, radius)
    g.BackgroundTransparency = 0.68
end

-- Piece d'or dessinee
local function coin(parent, size, pos)
    local c = card(parent, UDim2.fromOffset(size, size), pos, Vector2.new(0.5, 0.5), C(255, 176, 24), size, 3)
    local inner = frame(c, UDim2.fromScale(0.7, 0.7), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), C(255, 222, 74), size)
    make("TextLabel", {
        Text = "★", TextSize = size * 0.66, TextColor3 = C(214, 116, 6), Font = Enum.Font.GothamBold,
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
    }, inner)
    return c
end

-- Compteur arrondi : piece ou symbole a gauche, nombre a droite
local function counter(parent, size, pos, anchor, symbol)
    local f = card(parent, size, pos, anchor, WELL, 22)
    local icon
    if symbol then
        icon = label(f, symbol, 26, UDim2.fromOffset(44, size.Y.Offset), UDim2.fromOffset(2, 0))
    else
        icon = coin(f, 38, UDim2.new(0, 22, 0.5, 0))
    end
    return label(f, "0", 27, UDim2.new(1, -62, 1, 0), UDim2.fromOffset(48, 0), YELLOW), icon
end

-- Gros bouton en relief : il s'enfonce quand on appuie
local function button(parent, text, textSize, size, pos, color, onClick)
    local hit = make("TextButton", {
        Text = text, -- lu par les lecteurs d'ecran, le texte visible est dessine plus bas
        TextTransparency = 1,
        Size = size,
        Position = pos,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
    }, parent)
    local base = card(hit, UDim2.fromScale(1, 1), UDim2.new(), nil, color, 18, 5)
    local face = frame(hit, UDim2.new(1, 0, 1, -DEPTH), UDim2.new(), nil, color, 18)
    gradient(face, WHITE, C(222, 214, 232))
    gloss(face, 12)
    local b = { hit = hit, face = face, text = label(face, text, textSize, UDim2.fromScale(1, 1), UDim2.new()) }
    function b.paint(c)
        face.BackgroundColor3 = c
        base.BackgroundColor3 = c:Lerp(BLACK, 0.42)
    end
    function b.setText(t)
        hit.Text, b.text.Text = t, t
    end
    b.paint(color)
    local function sink(y)
        return function()
            face.Position = UDim2.fromOffset(0, y)
        end
    end
    hit.MouseButton1Down:Connect(sink(DEPTH - 2))
    hit.MouseButton1Up:Connect(sink(0))
    hit.MouseLeave:Connect(sink(0))
    hit.MouseEnter:Connect(sink(-2))
    hit.Activated:Connect(onClick)
    return b
end

-- Titre en relief : une copie noire decalee derriere
local function bigTitle(parent)
    for i = 1, 2 do
        local name = label(parent, "COIN RUNNER", 88, UDim2.new(1, 0, 0, 96), UDim2.fromOffset(0, if i == 1 then 9 else 0), if i == 1 then BLACK else WHITE)
        name.Font = BIG
        name.Rotation = -3
        name.UIStroke.Thickness = 6
        if i == 2 then
            gradient(name, C(255, 236, 70), C(255, 96, 60))
        end
    end
end

function Hud.format(n)
    local text = tostring(math.floor(n))
    local result = text:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    return result
end

-- actions : play, menu, pause, resume, buy(id), equip(id), try(type, id), leaderboard() -> liste
function Hud.new(playerGui, config, actions)
    local self = setmetatable({}, Hud)
    self.cfg, self.actions = config, actions
    self.gui = make("ScreenGui", {
        Name = "CoinHud", ResetOnSpawn = false, IgnoreGuiInset = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, -- un enfant est toujours devant son parent
    }, playerGui)
    self.scales = {}
    self.screens, self.popups = {}, {}
    self.base, self.clock = 1, 0
    self.bestTime = 0
    self:buildRun()
    self:buildMenu()
    self:buildShop()
    self:buildBoard()
    self:buildOver()
    self:buildPause()
    self:buildIntro()
    self:buildAdmin()

    local function resize()
        local size = self.gui.AbsoluteSize
        self.base = math.clamp(math.min(size.X / 560, size.Y / 610), 0.5, 1.4)
        for _, item in self.scales do
            item.scale.Scale = self.base * item.pop
        end
    end
    self.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    return self
end

-- Adapte un bloc a l'ecran ; renvoie aussi son "rebond" (voir animate)
function Hud:scaled(f)
    local item = { scale = make("UIScale", {}, f), pop = 1, speed = 0 }
    table.insert(self.scales, item)
    return f, item
end

local function bounce(item, from)
    item.pop, item.speed = from, 0
end

-- Petits rebonds elastiques, a chaque image
function Hud:animate(dt)
    dt = math.min(dt, 1 / 30)
    self.clock += dt
    if self.flash.Visible then
        self.flash.BackgroundTransparency += dt * 2
        self.flash.Visible = self.flash.BackgroundTransparency < 1
    end
    for _, item in self.scales do
        if item.pop ~= 1 or item.speed ~= 0 then
            item.speed += ((1 - item.pop) * 420 - item.speed * 22) * dt
            item.pop += item.speed * dt
            if math.abs(item.pop - 1) < 0.002 and math.abs(item.speed) < 0.02 then
                item.pop, item.speed = 1, 0
            end
            item.scale.Scale = self.base * item.pop
        end
    end
    self.startScale.Scale = 1 + 0.025 * math.sin(self.clock * 4)
end

function Hud:panel(name, title, height, color)
    local f, item = self:scaled(card(self.gui, UDim2.fromOffset(500, height), UDim2.new(0.5, 0, 0.5, 16), Vector2.new(0.5, 0.5), PANEL, 28, 6))
    gradient(f, WHITE, C(206, 196, 236))
    -- bandeau du titre, a cheval sur le bord
    local banner = card(f, UDim2.fromOffset(350, 66), UDim2.new(0.5, 0, 0, 6), Vector2.new(0.5, 0.5), color, 20, 5)
    banner.Rotation = -2
    gradient(banner, WHITE, C(222, 214, 232))
    gloss(banner, 12)
    local heading = label(banner, title, 36, UDim2.fromScale(1, 1), UDim2.new())
    self.screens[name] = f
    self.popups[name] = item
    return f, heading
end

-- ===== Pendant la course =====
function Hud:buildRun()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.run = root

    -- minuteur, tout en haut a gauche
    local top, timerPop = self:scaled(frame(root, UDim2.fromOffset(270, 134), UDim2.fromOffset(18, 18)))
    self.timerPop = timerPop
    self.timerBox = card(top, UDim2.fromOffset(270, 76), UDim2.new(), nil, PANEL, 22, 5)
    gradient(self.timerBox, WHITE, C(206, 196, 236))
    gloss(self.timerBox, 14)
    label(self.timerBox, "⏱️", 38, UDim2.fromOffset(60, 76), UDim2.fromOffset(4, 0))
    -- aligne a gauche : les chiffres ne tremblent pas
    self.timer = label(self.timerBox, "0:00.00", 48, UDim2.new(1, -74, 1, 0), UDim2.fromOffset(68, 5), WHITE, Enum.TextXAlignment.Left)
    self.timer.Font = BIG
    self.target = counter(top, UDim2.fromOffset(180, 44), UDim2.fromOffset(0, 88), nil, "🏆")

    local right = self:scaled(frame(root, UDim2.fromOffset(72, 76), UDim2.new(1, -18, 0, 18), Vector2.new(1, 0)))
    local stop = button(right, "", 30, UDim2.fromScale(1, 1), UDim2.new(), BLUE, self.actions.pause)
    for side = -1, 1, 2 do
        card(stop.face, UDim2.fromOffset(11, 32), UDim2.new(0.5, side * 11, 0.5, 0), Vector2.new(0.5, 0.5), WHITE, 4, 3)
    end

    self.boardButton = self:scaled(frame(root, UDim2.fromOffset(140, 80), UDim2.new(0, 18, 1, -20), Vector2.new(0, 1)))
    self.boardText = button(self.boardButton, "🛹 0", 36, UDim2.fromScale(1, 1), UDim2.new(), ORANGE, self.actions.board)

    local list = self:scaled(frame(root, UDim2.fromOffset(230, 300), UDim2.new(1, -18, 1, -20), Vector2.new(1, 1)))
    make("UIListLayout", { Padding = UDim.new(0, 14), VerticalAlignment = Enum.VerticalAlignment.Bottom }, list)
    self.bars = {}
    local function bar(id, icon, total)
        local row = frame(list, UDim2.new(1, 0, 0, 40), UDim2.new())
        local track = card(row, UDim2.new(1, -30, 0, 24), UDim2.fromOffset(30, 8), nil, WELL, 12)
        local fill = frame(track, UDim2.fromScale(1, 1), UDim2.new(), nil, YELLOW, 12)
        gradient(fill, WHITE, C(255, 190, 150))
        local badge = card(row, UDim2.fromOffset(44, 44), UDim2.fromOffset(0, -2), nil, PINK, 22)
        label(badge, icon, 25, UDim2.fromScale(1, 1), UDim2.new())
        row.Visible = false
        self.bars[id] = { row = row, fill = fill, total = total }
    end
    bar("board", "🛹", self.cfg.BOARD_TIME)
    for _, power in self.cfg.POWERS do
        bar(power.Id, power.Icon, power.Base)
    end

    self.toastLabel, self.toastPop = self:scaled(frame(root, UDim2.fromOffset(540, 60), UDim2.fromScale(0.5, 0.26), Vector2.new(0.5, 0.5)))
    self.toastText = label(self.toastLabel, "", 42, UDim2.fromScale(1, 1), UDim2.new(), YELLOW)
    self.toastText.Rotation = -3
    self.toastLeft = 0
end

function Hud:say(text, seconds)
    self.toastText.Text = text
    self.toastLeft = seconds or 1.5
    bounce(self.toastPop, 0.5)
end

function Hud:updateRun(dt, sim)
    local hundredths = math.floor(sim.clean * 100)
    self.timer.Text = self.cfg.formatTime(hundredths)
    local stopped = sim.stopped or sim.dead
    -- rouge et fige apres une piece, jaune quand le record est battu
    if stopped and not self.stopped then
        bounce(self.timerPop, 1.25)
    end
    self.stopped = stopped
    self.timerBox.BackgroundColor3 = if stopped then RED else PANEL
    self.timer.TextColor3 = if self.bestTime > 0 and hundredths > self.bestTime then YELLOW else WHITE
    self.boardText.setText("🛹 " .. sim.boards)
    self.boardButton.Visible = sim.boards > 0 and sim.board <= 0
    for id, bar in self.bars do
        local left = if id == "board" then sim.board else sim.powers[id]
        local total = if id == "board" then bar.total else sim.durations[id]
        bar.row.Visible = left > 0
        bar.fill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
    end
    self.toastLeft -= dt
    self.toastLabel.Visible = self.toastLeft > 0
end

-- ===== Menus =====
function Hud:buildMenu()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.menu = root
    local title, titlePop = self:scaled(frame(root, UDim2.fromOffset(540, 160), UDim2.new(0.5, 0, 0, 20), Vector2.new(0.5, 0)))
    bigTitle(title)
    self.wallet = counter(title, UDim2.fromOffset(170, 44), UDim2.fromOffset(92, 112))
    self.best = counter(title, UDim2.fromOffset(170, 44), UDim2.fromOffset(278, 112), nil, "🏆")

    local bottom = self:scaled(frame(root, UDim2.fromOffset(460, 190), UDim2.new(0.5, 0, 1, -22), Vector2.new(0.5, 1)))
    local start = button(bottom, "JOUER", 58, UDim2.fromOffset(460, 100), UDim2.fromOffset(230, 50), GREEN, self.actions.play)
    start.text.Font = BIG
    start.text.Position = UDim2.fromOffset(0, 7)
    start.hit.AnchorPoint = Vector2.new(0.5, 0.5)
    self.startScale = make("UIScale", {}, start.hit)
    button(bottom, "Boutique", 30, UDim2.fromOffset(222, 72), UDim2.fromOffset(0, 118), ORANGE, function()
        self:show("shop")
        self:openTab("Bonus")
    end)
    button(bottom, "Classement", 30, UDim2.fromOffset(222, 72), UDim2.fromOffset(238, 118), BLUE, function()
        self:show("board")
        self:loadBoard()
    end)
    self.popups.menu = titlePop
end

-- Carte d'un accessoire : couleur de rarete, image de l'objet, nom et prix
function Hud:itemCard(shelf, item, onClick)
    local rare, color = self.cfg.rarity(item)
    local hit = make("TextButton", { Text = item.Name, TextTransparency = 1, Size = UDim2.fromOffset(142, 166), BackgroundTransparency = 1, AutoButtonColor = false }, shelf)
    local box = card(hit, UDim2.fromScale(1, 1), UDim2.new(), nil, Color3.fromHex(color), 16, 4)
    gradient(box, WHITE, C(110, 96, 140))
    local glow = frame(box, UDim2.fromOffset(104, 104), UDim2.fromOffset(19, 18), nil, WHITE, 52)
    glow.BackgroundTransparency = 0.72
    local swatch = card(box, UDim2.fromOffset(70, 70), UDim2.fromOffset(36, 34), nil, WHITE, 18, 3)
    gradient(swatch, Color3.fromHex(item.Colors[1]), Color3.fromHex(item.Colors[2]), 45)
    local picture = make("ImageLabel", { Size = UDim2.fromOffset(132, 144), Position = UDim2.fromOffset(5, 2), BackgroundTransparency = 1, Visible = false }, box)
    label(box, rare, 14, UDim2.fromOffset(100, 18), UDim2.fromOffset(8, 4), WHITE, Enum.TextXAlignment.Left)
    local base = frame(box, UDim2.fromOffset(142, 48), UDim2.fromOffset(0, 118), nil, BLACK, 16)
    base.BackgroundTransparency = 0.25
    label(base, item.Name, 18, UDim2.fromOffset(142, 22), UDim2.fromOffset(0, 3))
    local note = label(base, "", 17, UDim2.fromOffset(142, 20), UDim2.fromOffset(0, 24), YELLOW)
    hit.Activated:Connect(onClick)
    return { hit = hit, edge = box:FindFirstChildWhichIsA("UIStroke"), note = note, picture = picture, swatch = swatch }
end

-- Trois onglets : bonus, capes, skins. Une cape ou un skin s'essaie avant d'acheter.
function Hud:buildShop()
    local f = self:panel("shop", "Boutique", 560, ORANGE)
    self.shop = f
    -- auvent raye rouge et blanc, derriere le titre
    for i = 0, 11 do
        card(f, UDim2.fromOffset(40, 44), UDim2.fromOffset(10 + i * 40, 6), nil, if i % 2 == 0 then RED else WHITE, 15, 3)
    end
    f:FindFirstChildWhichIsA("Frame").ZIndex = 2 -- le titre passe devant
    self.tabs, self.pages = {}, {}
    for i, tab in { { "Bonus", "Bonus" }, { "Cape", "Capes" }, { "Skin", "Skins" } } do
        local id = tab[1]
        self.tabs[id] = button(f, tab[2], 24, UDim2.fromOffset(146, 50), UDim2.fromOffset(20 + (i - 1) * 157, 62), GREY, function()
            self:openTab(id)
        end)
        self.pages[id] = frame(f, UDim2.fromOffset(460, 356), UDim2.fromOffset(20, 124))
    end

    self.shopRows = {}
    local function row(i, id, icon, name, desc)
        local r = card(self.pages.Bonus, UDim2.fromOffset(460, 62), UDim2.fromOffset(0, (i - 1) * 70), nil, ROW, 16, 3)
        local badge = card(r, UDim2.fromOffset(48, 48), UDim2.fromOffset(8, 7), nil, PINK, 14, 3)
        label(badge, icon, 29, UDim2.fromScale(1, 1), UDim2.new())
        label(r, name, 23, UDim2.fromOffset(250, 28), UDim2.fromOffset(66, 5), WHITE, Enum.TextXAlignment.Left)
        local info = label(r, desc, 17, UDim2.fromOffset(250, 20), UDim2.fromOffset(66, 34), C(232, 224, 255), Enum.TextXAlignment.Left)
        local b = button(r, "", 23, UDim2.fromOffset(118, 50), UDim2.fromOffset(334, 5), GREEN, function()
            self.actions.buy(id)
        end)
        local money = coin(b.face, 26, UDim2.new(0, 25, 0.5, 0))
        self.shopRows[id] = { button = b, info = info, coin = money }
    end
    for i, power in self.cfg.POWERS do
        row(i, power.Id, power.Icon, power.Name, power.Desc)
    end
    row(#self.cfg.POWERS + 1, "board", "🛹", "Skate", "Te protège une fois")

    -- capes et skins : une grille de cartes et un gros bouton
    self.itemCards, self.picked, self.itemButton, self.shelves = {}, {}, {}, {}
    for kind, list in { Cape = self.cfg.CAPES, Skin = self.cfg.SKINS } do
        local page = self.pages[kind]
        local shelf = make("ScrollingFrame", {
            Size = UDim2.fromOffset(470, 276), Position = UDim2.fromOffset(-5, 4), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 6, ScrollBarImageColor3 = YELLOW, ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
        }, page)
        self.shelves[kind] = shelf
        for _, item in list do
            local view = self:itemCard(shelf, item, function()
                self.picked[kind] = item.Id
                self:drawItems()
                self.actions.try(kind, item.Id)
            end)
            self.itemCards[item.Id] = view
        end
        self.itemButton[kind] = button(page, "", 27, UDim2.fromOffset(460, 62), UDim2.fromOffset(0, 290), GREEN, function()
            local id, data = self.picked[kind], self.data
            if not id then
                return
            elseif not self.cfg.owns(data, id) then
                self.actions.buy(id)
            elseif kind == "Cape" or data.Skin ~= id then
                self.actions.equip(id)
            end
        end)
    end
    self.shopCoins = counter(f, UDim2.fromOffset(190, 46), UDim2.fromOffset(20, 494))
    button(f, "Retour", 27, UDim2.fromOffset(240, 58), UDim2.fromOffset(240, 488), RED, function()
        self:show("menu")
    end)
end

function Hud:openTab(id)
    self.tab = id
    for name, page in self.pages do
        page.Visible = name == id
        self.tabs[name].paint(if name == id then ORANGE else GREY)
    end
    -- la fenetre se pousse pour laisser voir le personnage
    local size = self.gui.AbsoluteSize
    if id == "Bonus" then
        self.shop.AnchorPoint, self.shop.Position = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.5, 16)
    elseif size.Y > size.X then
        self.shop.AnchorPoint, self.shop.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -18)
    else
        self.shop.AnchorPoint, self.shop.Position = Vector2.new(1, 0.5), UDim2.new(1, -24, 0.5, 16)
    end
    if id ~= "Bonus" then
        local worn = self.data and self.data[id]
        self.picked[id] = if worn and worn ~= "" then worn else nil
        self:drawItems()
    end
    self.actions.try(nil)
end

-- "Cape" ou "Skin" quand on essaie des accessoires, sinon nil
function Hud:trying()
    return if self.screens.shop.Visible and self.tab ~= "Bonus" then self.tab else nil
end

function Hud:drawItems()
    local data = self.data
    if not (data and data.Owned) then
        return
    end
    for kind, list in { Cape = self.cfg.CAPES, Skin = self.cfg.SKINS } do
        local place = 0
        for _, item in list do
            local view = self.itemCards[item.Id]
            view.hit.Visible = if item.Gift then self.cfg.owns(data, item.Id) else not item.Creator or data.Creator == true
            if view.hit.Visible then
                view.hit.Position = UDim2.fromOffset(6 + place % 3 * 154, 6 + place // 3 * 178)
                place += 1
            end
            view.note.Text = if data[kind] == item.Id then "Sur toi" elseif self.cfg.owns(data, item.Id) then "À toi" else Hud.format(item.Price)
            local on = self.picked[kind] == item.Id
            view.edge.Color, view.edge.Thickness = if on then YELLOW else BLACK, if on then 6 else 4
            if self.tab == kind and view.hit.Visible then
                Preview.show(view, kind, item.Id)
            end
        end
        self.shelves[kind].CanvasSize = UDim2.fromOffset(0, math.ceil(place / 3) * 178 + 6)
        local b, id = self.itemButton[kind], self.picked[kind]
        local item = id and self.cfg.item(id)
        if not item then
            b.setText("Choisis une " .. (if kind == "Cape" then "cape" else "tenue"))
            b.paint(GREY)
        elseif not self.cfg.owns(data, id) then
            b.setText("Acheter : " .. Hud.format(item.Price))
            b.paint(if data.Coins >= item.Price then GREEN else GREY)
        elseif data[kind] ~= id then
            b.setText("Mettre")
            b.paint(GREEN)
        else
            b.setText(if kind == "Cape" then "Enlever" else "Sur toi")
            b.paint(if kind == "Cape" then RED else YELLOW)
        end
    end
end

-- Menu F2 du createur : chercher un pseudo, puis offrir ou reprendre ce qu'on veut
function Hud:buildAdmin()
    local f = self:panel("admin", "Menu Creator", 552, GREEN)
    local box = card(f, UDim2.fromOffset(314, 46), UDim2.fromOffset(20, 50), nil, WHITE, 14, 4)
    self.adminInput = make("TextBox", {
        Text = "", PlaceholderText = "Pseudo du joueur", TextSize = 23, Font = TEXT, TextColor3 = BLACK, ClearTextOnFocus = false,
        Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
    }, box)
    self.adminInput.FocusLost:Connect(function(enter)
        if enter then
            self:adminFind()
        end
    end)
    button(f, "Chercher", 23, UDim2.fromOffset(134, 52), UDim2.fromOffset(346, 48), BLUE, function()
        self:adminFind()
    end)
    self.adminNames = {}
    for i = 1, 3 do
        self.adminNames[i] = button(f, "", 19, UDim2.fromOffset(146, 46), UDim2.fromOffset(20 + (i - 1) * 157, 112), GREY, function()
            self:adminPick(self.adminFound[i])
        end)
        self.adminNames[i].text.TextTruncate = Enum.TextTruncate.AtEnd
    end
    self.adminNote = label(f, "", 19, UDim2.fromOffset(460, 24), UDim2.fromOffset(20, 166), YELLOW)
    local shelf = make("ScrollingFrame", {
        Size = UDim2.fromOffset(470, 244), Position = UDim2.fromOffset(15, 196), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 6, ScrollBarImageColor3 = YELLOW, ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(),
    }, f)
    self.adminCards, self.adminFound = {}, {}
    local place = 0
    for _, kind in { "Cape", "Skin" } do
        for _, item in if kind == "Cape" then self.cfg.CAPES else self.cfg.SKINS do
            if not item.Creator and item.Id ~= "ninja" then
                local view = self:itemCard(shelf, item, function()
                    self:adminGive(item.Id, not (self.adminGift and self.adminGift.Items[item.Id]))
                end)
                view.kind = kind
                view.hit.Name = "Offrir_" .. item.Id
                view.hit.Position = UDim2.fromOffset(6 + place % 3 * 154, 6 + place // 3 * 178)
                place += 1
                self.adminCards[item.Id] = view
            end
        end
    end
    shelf.CanvasSize = UDim2.fromOffset(0, math.ceil(place / 3) * 178 + 6)
    button(f, "+1 000 pièces", 21, UDim2.fromOffset(168, 56), UDim2.fromOffset(20, 452), ORANGE, function()
        self:adminGive("Coins", 1000)
    end)
    button(f, "+5 skates", 21, UDim2.fromOffset(136, 56), UDim2.fromOffset(198, 452), ORANGE, function()
        self:adminGive("Boards", 5)
    end)
    button(f, "Fermer", 23, UDim2.fromOffset(136, 56), UDim2.fromOffset(344, 452), RED, function()
        self.actions.closeAdmin()
    end)
    label(f, "Touche une carte pour offrir, encore une fois pour reprendre", 16, UDim2.fromOffset(460, 22), UDim2.fromOffset(20, 526), WHITE)
end

function Hud:openAdmin()
    self:show("admin")
    self.adminInput.Text = ""
    for id, view in self.adminCards do
        Preview.show(view, view.kind, id)
    end
    self:adminFind()
end

function Hud:drawAdmin(note)
    for i, b in self.adminNames do
        local found = self.adminFound[i]
        b.hit.Visible = found ~= nil
        if found then
            b.setText(found.Name)
            b.paint(if self.adminTarget and self.adminTarget.Id == found.Id then GREEN else GREY)
        end
    end
    for id, view in self.adminCards do
        local on = self.adminGift ~= nil and self.adminGift.Items[id] == true
        view.note.Text = if on then "Offert ✓" else "Offrir"
        view.edge.Color, view.edge.Thickness = if on then GREEN else BLACK, if on then 6 else 4
    end
    self.adminNote.Text = note or (if self.adminTarget then "Cadeaux pour " .. self.adminTarget.Name else "Écris un pseudo")
end

function Hud:adminFind()
    self.adminTarget, self.adminGift, self.adminFound = nil, nil, {}
    self:drawAdmin("Recherche...")
    self.adminFound = self.actions.admin("find", self.adminInput.Text) or {}
    if self.adminFound[1] then
        self:adminPick(self.adminFound[1])
    else
        self:drawAdmin("Aucun joueur avec ce pseudo")
    end
end

function Hud:adminPick(found)
    if not found then
        return
    end
    self.adminTarget, self.adminGift = found, nil
    self:drawAdmin()
    local gift = self.actions.admin("read", nil, found.Id)
    if self.adminTarget == found then
        self.adminGift = gift
        self:drawAdmin(if gift then nil else "Cadeaux illisibles, réessaie")
    end
end

function Hud:adminGive(what, value)
    local target = self.adminTarget
    if not target or not self.adminGift or self.adminBusy then
        return
    end
    self.adminBusy = true
    local gift = self.actions.admin("give", nil, target.Id, what, value)
    self.adminBusy = false
    if self.adminTarget == target then
        self.adminGift = gift or self.adminGift
        local item = self.cfg.item(what)
        local name = if item then item.Name elseif what == "Coins" then "+" .. value .. " pièces" else "+" .. value .. " skates"
        self:drawAdmin(if not gift then "Raté, réessaie" elseif value == false then name .. " : repris à " .. target.Name else name .. " : offert à " .. target.Name .. " !")
    end
end

-- Petit message en haut de l'ecran, dans n'importe quel menu
function Hud:toast(text)
    if self.toastBox then
        self.toastBox:Destroy()
    end
    local f = self:scaled(card(self.gui, UDim2.fromOffset(460, 62), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0), GREEN, 20, 5))
    f.ZIndex = 9
    gradient(f, WHITE, C(206, 236, 206))
    label(f, text, 22, UDim2.new(1, -20, 1, 0), UDim2.fromOffset(10, 0)).TextScaled = #text > 34
    self.toastBox = f
    task.delay(5, function()
        if self.toastBox == f then
            self.toastBox = nil
        end
        for i, item in self.scales do
            if item.scale.Parent == f then
                table.remove(self.scales, i)
                break
            end
        end
        f:Destroy()
    end)
end

function Hud:buildBoard()
    local f = self:panel("board", "Classement mondial", 540, BLUE)
    self.boardLines = {}
    for i = 1, 10 do
        local y = 50 + (i - 1) * 41
        local medal = ({ YELLOW, C(214, 222, 236), C(240, 150, 80) })[i]
        local line = card(f, UDim2.fromOffset(460, 34), UDim2.fromOffset(20, y), nil, if medal then ROW else WELL, 12, 3)
        local rank = card(line, UDim2.fromOffset(40, 34), UDim2.new(), nil, medal or GREY, 12, 3)
        label(rank, tostring(i), 21, UDim2.fromScale(1, 1), UDim2.new())
        local name = label(line, "", 21, UDim2.fromOffset(260, 34), UDim2.fromOffset(54, 0), WHITE, Enum.TextXAlignment.Left)
        name.TextTruncate = Enum.TextTruncate.AtEnd
        local score = label(line, "", 21, UDim2.fromOffset(130, 34), UDim2.fromOffset(318, 0), YELLOW, Enum.TextXAlignment.Right)
        self.boardLines[i] = { name = name, score = score }
    end
    button(f, "Retour", 27, UDim2.fromOffset(240, 58), UDim2.fromOffset(130, 468), RED, function()
        self:show("menu")
    end)
end

function Hud:loadBoard()
    self.boardLines[1].name.Text = "Chargement..."
    local list = self.actions.leaderboard()
    for i, line in self.boardLines do
        local entry = list[i]
        line.name.Text = if entry then (if entry.Creator then "👑 " else "") .. entry.Name elseif i == 1 then "Pas encore de record" else ""
        line.score.Text = if entry then self.cfg.formatTime(entry.Score) else ""
    end
end

function Hud:buildOver()
    local f, heading = self:panel("over", "Attrapé !", 350, RED)
    self.overTitle = heading
    self.overScore = label(f, "", 74, UDim2.new(1, 0, 0, 76), UDim2.fromOffset(0, 57), YELLOW)
    self.overScore.Font = BIG
    self.overInfo = counter(f, UDim2.fromOffset(190, 44), UDim2.new(0.5, 0, 0, 138), Vector2.new(0.5, 0))
    self.overRecord = label(f, "", 27, UDim2.new(1, 0, 0, 34), UDim2.fromOffset(0, 196))
    button(f, "Rejouer", 38, UDim2.fromOffset(276, 84), UDim2.fromOffset(20, 246), GREEN, self.actions.play)
    button(f, "Menu", 31, UDim2.fromOffset(168, 84), UDim2.fromOffset(312, 246), BLUE, self.actions.menu)
end

function Hud:buildPause()
    local f = self:panel("pause", "Pause", 170, BLUE)
    button(f, "Continuer", 36, UDim2.fromOffset(276, 84), UDim2.fromOffset(20, 62), GREEN, self.actions.resume)
    button(f, "Abandonner", 25, UDim2.fromOffset(168, 84), UDim2.fromOffset(312, 62), RED, self.actions.quit)
end

-- Film d'introduction : bandes de cinema, phrase, grand titre, bouton Passer
function Hud:buildIntro()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.intro = root
    frame(root, UDim2.fromScale(1, 0.09), UDim2.new(), nil, BLACK)
    frame(root, UDim2.fromScale(1, 0.09), UDim2.fromScale(0, 1), Vector2.new(0, 1), BLACK)
    local low = self:scaled(frame(root, UDim2.fromOffset(540, 60), UDim2.new(0.5, 0, 0.91, -16), Vector2.new(0.5, 1)))
    self.introText = label(low, "", 34, UDim2.fromScale(1, 1), UDim2.new())
    self.introTitle, self.introPop = self:scaled(frame(root, UDim2.fromOffset(540, 110), UDim2.fromScale(0.5, 0.36), Vector2.new(0.5, 0.5)))
    bigTitle(self.introTitle)
    local corner = self:scaled(frame(root, UDim2.fromOffset(150, 64), UDim2.new(1, -18, 0.09, 14), Vector2.new(1, 0)))
    button(corner, "Passer", 26, UDim2.fromOffset(150, 64), UDim2.new(), GREY, self.actions.skip)
    -- eclair blanc quand la partie commence
    self.flash = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new(), nil, WHITE)
    self.flash.BackgroundTransparency = 1
    self.flash.ZIndex = 10
    self.flash.Visible = false
end

function Hud:updateIntro(film)
    self.introText.Text = film.text
    if film.title and not self.introTitle.Visible then
        bounce(self.introPop, 2)
    end
    self.introTitle.Visible = film.title
end

function Hud:show(name)
    if self.screens.shop.Visible and name ~= "shop" then
        self.actions.try(nil) -- remet la tenue choisie
    end
    for id, screen in self.screens do
        screen.Visible = id == name or (id == "run" and (name == "pause"))
    end
    if self.popups[name] then
        bounce(self.popups[name], 0.7) -- la fenetre arrive en rebondissant
    end
end

function Hud:showOver(sim)
    local hundredths = math.floor(sim.clean * 100)
    self.overTitle.Text = if sim.deathReason == "caught" then "Attrapé !" else "Aïe !"
    self.overScore.Text = self.cfg.formatTime(hundredths)
    self.overInfo.Text = "+" .. Hud.format(hundredths * self.cfg.COINS_PER_SECOND // 100)
    self.overRecord.Text = ""
    self:show("over")
end

function Hud:setRecord(isRecord, best)
    self.overRecord.Text = if isRecord then "Nouveau record !" else "Record : " .. self.cfg.formatTime(best)
end

function Hud:setState(data)
    self.data = data
    self:drawItems()
    self.wallet.Text = Hud.format(data.Coins)
    self.bestTime = data.BestTime
    self.best.Text = if data.BestTime > 0 then self.cfg.formatTime(data.BestTime) else "-"
    self.target.Text = self.best.Text
    self.shopCoins.Text = Hud.format(data.Coins)
    local function setRow(id, price, info)
        local row = self.shopRows[id]
        row.info.Text = info
        row.button.setText(if price then Hud.format(price) else "MAX")
        row.coin.Visible = price ~= nil
        row.button.text.Position = UDim2.fromOffset(if price then 13 else 0, 0)
        row.button.paint(if not price then YELLOW elseif data.Coins >= price then GREEN else GREY)
    end
    for _, power in self.cfg.POWERS do
        local level = data.Levels[power.Id]
        local price = if level < self.cfg.MAX_LEVEL then self.cfg.upgradePrice(power, level) else nil
        setRow(power.Id, price, `{power.Desc} · niv. {level}/{self.cfg.MAX_LEVEL}`)
    end
    setRow("board", self.cfg.BOARD_PRICE, `Te protège une fois · tu en as {data.Boards}`)
end

return Hud
