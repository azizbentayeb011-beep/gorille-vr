--[[
    COIN RUNNER - interface : menu, boutique, classement, minuteur, fin de course
]]
local Preview = require(script.Parent:WaitForChild("Preview"))
local Trade = require(game:GetService("ReplicatedStorage"):WaitForChild("CoinRunner"):WaitForChild("Trade"))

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
    self.scales, self.gifts = {}, {}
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
    self:buildTrade()

    local function resize()
        local size = self.gui.AbsoluteSize
        self.base = math.clamp(math.min(size.X / 560, size.Y / 610), 0.5, 1.4)
        for _, item in self.scales do
            item.scale.Scale = self.base * item.pop * item.fit
        end
        self:placeMenu(size.Y > size.X, size)
        self:placeBoard(size.Y > size.X, size)
        self:placeWardrobes(size.Y > size.X, size)
        self:placeAdmin(size.Y > size.X, size)
        self:placeTrade(size.Y > size.X, size)
        self:placeOver(size.Y > size.X, size)
        self:drawItems()
    end
    self.resize = resize
    self.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    return self
end

-- Adapte un bloc a l'ecran ; renvoie aussi son "rebond" (voir animate)
function Hud:scaled(f)
    local item = { scale = make("UIScale", {}, f), pop = 1, speed = 0, fit = 1 }
    table.insert(self.scales, item)
    return f, item
end

local function bounce(item, from)
    item.pop, item.speed = from, 0
end

-- Petits rebonds elastiques, a chaque image
function Hud:animate(dt)
    if self.invite then
        self:drawInvite()
    end
    if self.trade then
        self:drawTradeBar()
    end
    if #self.gifts > 0 then
        self:drawGift()
    end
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
            item.scale.Scale = self.base * item.pop * item.fit
        end
    end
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

-- Texte fin et condense de l'accueil ; avec onClick, c'est un bouton
local CONDENSED = "rbxasset://fonts/families/RobotoCondensed.json"
local function plain(parent, text, size, box, pos, color, bold, align, onClick)
    local l = make(if onClick then "TextButton" else "TextLabel", {
        Text = text, TextSize = size, Size = box, Position = pos, TextColor3 = color,
        FontFace = Font.new(CONDENSED, if bold then Enum.FontWeight.Bold else Enum.FontWeight.Regular),
        TextXAlignment = align or Enum.TextXAlignment.Left, BackgroundTransparency = 1,
    }, parent)
    if onClick then
        l.AutoButtonColor = false
        l.Activated:Connect(onClick)
    end
    return l
end

-- ===== Pendant la course =====
local SOFT, LIGHT = C(196, 198, 212), C(244, 245, 250)
local DIM, LINE, MINE, INK = C(174, 180, 196), C(23, 26, 34), C(52, 59, 75), C(10, 11, 15)
local ACCENT = C(236, 50, 44)
local DARK = C(15, 17, 24)

function Hud:buildRun()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.run = root

    -- bords rouges apres un premier choc contre un train
    self.danger = {}
    for i, side in { { 0, 0, 0.16, 1 }, { 1, 0, 0.16, 1 }, { 0, 0, 1, 0.18 }, { 0, 1, 1, 0.18 } } do
        local tall = i <= 2
        local f = frame(root, UDim2.new(side[3], 0, side[4], if tall then 120 else 60), UDim2.new(side[1], 0, side[2], if side[2] == 1 then 0 else -60), Vector2.new(side[1], side[2]), C(255, 10, 10))
        f.Name, f.Visible = "Danger", false
        self.danger[i] = { frame = f, fade = make("UIGradient", { Rotation = ({ 0, 180, 90, 270 })[i] }, f) }
    end

    -- touches du clavier, en bas a gauche : elles s'allument en blanc quand on appuie
    self.keys = {}
    self.keyboard = self:scaled(frame(root, UDim2.fromOffset(196, 128), UDim2.new(0, 22, 1, -22), Vector2.new(0, 1)))
    self.keyboard.Visible = false
    for i, key in { { "left", "Q" }, { "slide", "S" }, { "right", "D" }, { "jump", "Z" } } do
        local cap = plain(self.keyboard, key[2], 28, UDim2.fromOffset(60, 60), if i == 4 then UDim2.fromOffset(68, 0) else UDim2.fromOffset((i - 1) * 68, 68), WHITE, true, Enum.TextXAlignment.Center)
        cap.Name, cap.BackgroundColor3, cap.BackgroundTransparency, cap.BorderSizePixel = "Touche_" .. key[1], C(26, 20, 32), 0.28, 0
        round(cap, 6)
        self.keys[key[1]] = cap
    end

    -- minuteur, tout en haut a gauche
    local top, timerPop = self:scaled(frame(root, UDim2.fromOffset(270, 134), UDim2.fromOffset(18, 18)))
    self.timerPop = timerPop
    self.timerBox = frame(top, UDim2.fromOffset(230, 98), UDim2.new(), nil, DARK, 3)
    self.timerBox.BackgroundTransparency = 0.12
    frame(self.timerBox, UDim2.new(0, 4, 1, 0), UDim2.new(), nil, ACCENT)
    -- aligne a gauche : les chiffres ne tremblent pas
    self.timer = plain(self.timerBox, "0:00.00", 52, UDim2.new(1, -32, 0, 56), UDim2.fromOffset(18, 8), WHITE, true)
    self.target = plain(self.timerBox, "", 20, UDim2.new(1, -32, 0, 24), UDim2.fromOffset(18, 64), DIM)

    local right = self:scaled(frame(root, UDim2.fromOffset(68, 68), UDim2.new(1, -18, 0, 18), Vector2.new(1, 0)))
    local stop = plain(right, "", 20, UDim2.fromScale(1, 1), UDim2.new(), WHITE, true, nil, self.actions.pause)
    stop.Name, stop.BackgroundColor3, stop.BackgroundTransparency, stop.BorderSizePixel = "Pause", DARK, 0.12, 0
    round(stop, 3)
    for side = -1, 1, 2 do
        frame(stop, UDim2.fromOffset(8, 28), UDim2.new(0.5, side * 8, 0.5, 0), Vector2.new(0.5, 0.5), LIGHT)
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
        bounce(self.timerPop, 1.15)
    end
    self.stopped = stopped
    self.timerBox.BackgroundColor3 = if stopped then ACCENT else DARK
    self.target.TextColor3 = if stopped then WHITE else DIM
    self.timer.TextColor3 = if self.bestTime > 0 and hundredths > self.bestTime and not stopped then C(255, 194, 58) else WHITE
    -- un flash, puis les bords restent rouges jusqu'a ce que le choc soit oublie
    local strong = sim:danger()
    for _, side in self.danger do
        side.frame.Visible = strong > 0
        if strong ~= self.dangerShown then
            side.fade.Transparency = NumberSequence.new(1 - 0.85 * strong, 1)
        end
    end
    self.dangerShown = strong
    self.toastLeft -= dt
    self.toastLabel.Visible = self.toastLeft > 0
end

-- ===== Menus =====

-- Accueil : la ville de nuit derriere, du texte simple devant
function Hud:buildMenu()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.menu = root
    -- ombres a gauche et en bas, pour bien lire
    local function shade(rotation, points)
        local g = make("UIGradient", { Rotation = rotation }, frame(root, UDim2.fromScale(1, 1), UDim2.new(), nil, C(6, 4, 22)))
        g.Transparency = NumberSequence.new(points)
    end
    shade(0, { NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 1) })
    shade(90, { NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 1), NumberSequenceKeypoint.new(1, 0.15) })

    self.modeList, self.modeScale = self:scaled(frame(root, UDim2.fromOffset(440, 110 + 52 * (#self.cfg.MODES - 1)), UDim2.new()))
    self.modes = {}
    for i, mode in self.cfg.MODES do
        self.modes[i] = plain(self.modeList, mode.Name, 34, UDim2.fromOffset(440, 52), UDim2.new(), SOFT, false, nil, function()
            self:pickMode(mode.Id)
        end)
    end
    self.modeLine = frame(self.modeList, UDim2.fromOffset(26, 3), UDim2.new(), nil, C(236, 50, 44))
    self.modeInfo = plain(self.modeList, "", 21, UDim2.fromOffset(400, 30), UDim2.new(), LIGHT)

    self.nav = self:scaled(frame(root, UDim2.fromOffset(330, 50), UDim2.new()))
    local x = 0
    local function link(text, width, onClick)
        local l = plain(self.nav, text, 26, UDim2.fromOffset(width, 50), UDim2.fromOffset(x, 0), SOFT, true, nil, onClick)
        x += width
        return l
    end
    link("Boutique", 117, function()
        self:show("shop")
        self:openTab("Cape")
    end)
    link("Inventaire", 129, function()
        self:show("bag")
        self:openTab("Skin")
    end)
    link("Top", 62, function()
        self:show("board")
        self:loadBoard(self.modeId)
    end)
    self.tradeButton = link("Échanges", 120, function()
        self:openTrade()
    end)
    self.creatorButton = link("Creator", 110, function()
        self.actions.openAdmin()
    end)
    self.creatorButton.Visible = false -- seulement pour le createur

    self.purse = self:scaled(frame(root, UDim2.fromOffset(160, 60), UDim2.new()))
    self.wallet = plain(self.purse, "0", 27, UDim2.fromOffset(160, 32), UDim2.new(), LIGHT, true, Enum.TextXAlignment.Right)
    plain(self.purse, "pièces", 20, UDim2.fromOffset(160, 24), UDim2.fromOffset(0, 31), SOFT, false, Enum.TextXAlignment.Right)
    self.start = self:scaled(frame(root, UDim2.fromOffset(200, 74), UDim2.new()))
    local go = plain(self.start, "Jouer", 38, UDim2.fromScale(1, 1), UDim2.new(), C(12, 12, 16), true, Enum.TextXAlignment.Center, self.actions.play)
    go.BackgroundColor3, go.BackgroundTransparency, go.BorderSizePixel = C(248, 248, 250), 0, 0
    round(go, 4)
    go.MouseEnter:Connect(function()
        go.BackgroundColor3 = C(255, 214, 90)
    end)
    go.MouseLeave:Connect(function()
        go.BackgroundColor3 = C(248, 248, 250)
    end)
    self:pickMode("normal")
end

-- Mode choisi : en grand, avec son explication et le record
function Hud:pickMode(id)
    self.modeId = id
    self.actions.mode(id)
    local y = 0
    for i, mode in self.cfg.MODES do
        local l, on = self.modes[i], mode.Id == id
        l.Position = UDim2.fromOffset(0, y)
        l.Size = UDim2.fromOffset(440, if on then 72 else 52)
        l.TextSize, l.TextColor3 = if on then 66 else 34, if on then C(255, 255, 255) else SOFT
        l.FontFace = Font.new(CONDENSED, if on then Enum.FontWeight.Bold else Enum.FontWeight.Regular)
        y += if on then 72 else 52
        if on then
            self.modeLine.Position = UDim2.fromOffset(2, y + 12)
            self.modeInfo.Position = UDim2.fromOffset(40, y - 1)
            y += 38
        end
    end
    self:drawRecord()
end

function Hud:drawRecord()
    local best = if self.data then self.cfg.best(self.data, self.modeId) else 0
    self.bestTime = best
    local text = if best > 0 then self.cfg.formatTime(best) else "-"
    self.modeInfo.Text = self.cfg.mode(self.modeId).Info .. (if best > 0 then "  ·  Record " .. text else "")
    self.target.Text = "Record  " .. text
end

-- Telephone droit : liste en bas, grand bouton sur toute la largeur. Sinon : liste a gauche, bouton a droite.
function Hud:placeMenu(tall, size)
    local k = self.base
    self.modeScale.fit = if tall then 0.84 else 1 -- telephone droit : la liste reste sous le personnage
    self.modeScale.scale.Scale = k * self.modeScale.pop * self.modeScale.fit
    local edge = if tall then 24 else math.max(30, size.X * 0.055)
    local function put(f, x, y, ax, ay)
        f.AnchorPoint, f.Position = Vector2.new(ax, ay), UDim2.new(ax, x, if ay == 0.5 then 0.5 else 1, y)
    end
    local wide = if tall then (size.X - 2 * edge) / k else 200
    self.start.Size = UDim2.fromOffset(wide, 74)
    put(self.start, -edge, -24, 1, 1)
    -- telephone droit : Echanges et Creator passent sur une deuxieme ligne
    self.nav.Size = UDim2.fromOffset(330, if tall then 94 else 50)
    self.tradeButton.Position = UDim2.fromOffset(if tall then 0 else 308, if tall then 44 else 0)
    self.creatorButton.Position = UDim2.fromOffset(if tall then 129 else 428, if tall then 44 else 0)
    if tall then
        put(self.nav, edge, -24 - 82 * k, 0, 1)
        put(self.purse, -edge, -24 - 84 * k, 1, 1)
        put(self.modeList, edge, -24 - 190 * k, 0, 1)
    else
        put(self.nav, edge, -24 - 12 * k, 0, 1)
        put(self.purse, -edge - 220 * k, -24 - 7 * k, 1, 1)
        put(self.modeList, edge, -12 * k, 0, 0.5)
    end
end

-- Boutique et inventaire : plein ecran sombre a gauche, le personnage reste visible a droite
-- (en haut sur un telephone droit). Une cape ou un skin s'essaie avant d'acheter.
local PHOTO, TILE = C(13, 15, 21), C(43, 48, 61)

local function flat(parent, text, size, box, pos, back, color, onClick)
    local b = plain(parent, text, size, box, pos, color, true, Enum.TextXAlignment.Center, onClick)
    b.BackgroundTransparency, b.BackgroundColor3, b.BorderSizePixel = 0, back, 0
    round(b, 3)
    return b
end

-- Image d'un objet, avec le prix en geant derriere et sa rarete en bas
local function photo(parent, item, size, color)
    local box = frame(parent, size, UDim2.fromOffset(7, 7), nil, PHOTO, 2)
    box.ClipsDescendants = true
    gradient(box, WHITE, Color3.fromHex(color):Lerp(WHITE, 0.35))
    local number = plain(box, if item.Price > 0 then tostring(item.Price) else "", 64, UDim2.fromScale(1, 1), UDim2.new(), WHITE, true, Enum.TextXAlignment.Center)
    number.TextTransparency = 0.86
    local swatch = frame(box, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), WHITE, 10)
    gradient(swatch, Color3.fromHex(item.Colors[1]), Color3.fromHex(item.Colors[2]), 45)
    local picture = make("ImageLabel", { Size = UDim2.fromScale(1.02, 1.1), Position = UDim2.fromScale(0.5, 0), AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Visible = false }, box)
    frame(box, UDim2.new(1, 0, 0, 4), UDim2.new(0, 0, 1, -4), nil, Color3.fromHex(color))
    return box, picture, swatch
end

function Hud:wardrobe(name, title, kinds)
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens[name] = root
    local back = frame(root, UDim2.new(1, 0, 1, 120), UDim2.fromOffset(0, -120), nil, C(7, 8, 12))
    local shadow = make("UIGradient", {}, back)
    local f = self:scaled(frame(root, UDim2.fromOffset(900, 560), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)))
    plain(f, title, 42, UDim2.fromOffset(190, 52), UDim2.new(), WHITE, true)
    local dash = frame(f, UDim2.fromOffset(24, 3), UDim2.fromOffset(190, 26), nil, ACCENT)
    local note = plain(f, "", 24, UDim2.fromOffset(200, 52), UDim2.fromOffset(228, 0), LIGHT, true)
    plain(f, "‹  Retour", 27, UDim2.fromOffset(110, 52), UDim2.new(1, -110, 0, 0), DIM, true, Enum.TextXAlignment.Right, function()
        self:show("menu")
    end).Name = "Retour_" .. name
    local w = { frame = f, back = back, shadow = shadow, dash = dash, note = note, tabs = {}, shelves = {}, cards = {} }
    self.wardrobes[name] = w
    for i, kind in kinds do
        local tab = plain(f, kind .. "s", 25, UDim2.fromOffset(60, 44), UDim2.fromOffset((i - 1) * 84, 58), DIM, true, nil, function()
            self:openTab(kind)
        end)
        w.tabs[kind] = { label = tab, line = frame(tab, UDim2.new(0, 56, 0, 3), UDim2.new(0, 0, 1, -5), nil, ACCENT) }
        w.shelves[kind] = make("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = C(138, 143, 156),
            CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
        }, f)
    end
    return w
end

function Hud:pick(kind, id)
    self.picked[kind] = id
    self.actions.try(kind, id)
    self:drawItems()
end

-- Acheter, mettre ou enlever
function Hud:take(kind, id)
    local data = self.data
    if not self.cfg.owns(data, id) then
        if data.Coins >= self.cfg.item(id).Price then
            self.picked[kind] = id
            self.actions.buy(id)
        end
    elseif kind == "Cape" or data.Skin ~= id then
        self.picked[kind] = if data[kind] == id then nil else id
        self.actions.equip(id)
    end
end

function Hud:buildShop()
    self.wardrobes, self.picked = {}, {}
    local lists = { Cape = self.cfg.CAPES, Skin = self.cfg.SKINS }
    local shop = self:wardrobe("shop", "Boutique", { "Cape", "Skin" })
    for kind, list in lists do
        for _, item in list do
            local rare, color = self.cfg.rarity(item)
            local hit = frame(shop.shelves[kind], UDim2.fromOffset(280, 130), UDim2.new(), nil, LINE, 3)
            hit.Name = item.Id
            local edge = make("UIStroke", { Thickness = 2, Color = LIGHT, Enabled = false }, hit)
            local _, picture, swatch = photo(hit, item, UDim2.fromOffset(116, 116), color)
            plain(hit, item.Name, 22, UDim2.new(1, -138, 0, 24), UDim2.fromOffset(134, 6), LIGHT, true).TextTruncate = Enum.TextTruncate.AtEnd
            plain(hit, rare, 17, UDim2.new(1, -138, 0, 18), UDim2.fromOffset(134, 29), Color3.fromHex(color):Lerp(WHITE, 0.4))
            local get = flat(hit, "", 20, UDim2.new(1, -141, 0, 36), UDim2.fromOffset(134, 50), LIGHT, INK, function()
                self:take(kind, item.Id)
            end)
            get.Name = "Prendre_" .. item.Id
            local try = flat(hit, "Essayer", 20, UDim2.new(1, -141, 0, 34), UDim2.fromOffset(134, 89), TILE, LIGHT, function()
                self:pick(kind, item.Id)
            end)
            try.Name = "Essayer_" .. item.Id
            local view = { hit = hit, edge = edge, picture = picture, swatch = swatch, get = get, try = try }
            shop.cards[item.Id] = view
            if self.cfg.pass(item.Id) then -- en vente aussi contre des Robux
                view.robux = flat(hit, "", 17, UDim2.new(1, -141, 0, 24), UDim2.fromOffset(134, 75), C(0, 150, 92), WHITE, function()
                    self.actions.robux(item.Id)
                end)
                view.robux.Name, view.robux.Visible = "Robux_" .. item.Id, false
                task.spawn(function() -- le vrai prix est celui choisi sur Roblox
                    view.price = self.actions.robuxPrice(item.Id)
                    self:drawItems()
                end)
            end
        end
    end

    -- inventaire : une case par objet, cadenas sur ce qu'on n'a pas, et la barre pour porter
    local bag = self:wardrobe("bag", "Inventaire", { "Skin", "Cape" })
    for kind, list in lists do
        for _, item in list do
            local _, color = self.cfg.rarity(item)
            local hit = flat(bag.shelves[kind], "", 20, UDim2.fromOffset(140, 132), UDim2.new(), LINE, LIGHT, function()
                self:pick(kind, item.Id)
            end)
            hit.Name, hit.AutoButtonColor = "Case_" .. item.Id, false
            local edge = make("UIStroke", { Thickness = 2, Color = LIGHT, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hit)
            local box, picture, swatch = photo(hit, item, UDim2.new(1, -14, 0, 92), color)
            box:FindFirstChildWhichIsA("TextLabel").Visible = false
            picture.Size = UDim2.fromOffset(98, 107)
            local note = plain(hit, "", 19, UDim2.new(1, -16, 0, 26), UDim2.fromOffset(9, 102), LIGHT, true)
            -- cadenas dessine : anse et boitier
            local lock = frame(hit, UDim2.fromOffset(27, 27), UDim2.new(1, -34, 0, 7), nil, C(7, 8, 12), 2)
            local loop = frame(lock, UDim2.fromOffset(9, 11), UDim2.fromOffset(9, 5), nil, nil, 5)
            make("UIStroke", { Thickness = 2, Color = LIGHT }, loop)
            frame(lock, UDim2.fromOffset(15, 10), UDim2.fromOffset(6, 12), nil, LIGHT, 2)
            bag.cards[item.Id] = { hit = hit, edge = edge, picture = picture, swatch = swatch, note = note, lock = lock }
        end
    end
    local bar = frame(bag.frame, UDim2.fromOffset(400, 64), UDim2.new(), nil, PHOTO, 3)
    self.wearBar = bar
    self.wearName = plain(bar, "", 24, UDim2.new(0.52, -14, 0, 28), UDim2.fromOffset(14, 7), LIGHT, true)
    self.wearRare = plain(bar, "", 18, UDim2.new(0.52, -14, 0, 20), UDim2.fromOffset(14, 35), DIM)
    self.wearButton = flat(bar, "", 24, UDim2.new(0.48, -8, 1, -16), UDim2.new(0.52, 0, 0, 8), LIGHT, INK, function()
        local kind = self.tab
        local id = self.picked[kind]
        if not id then
            return
        elseif self.cfg.owns(self.data, id) then
            self:take(kind, id)
        else -- pas encore a toi : la boutique s'ouvre sur cet objet
            self:show("shop")
            self:openTab(kind)
            self:pick(kind, id)
            local w = self.wardrobes.shop
            w.shelves[kind].CanvasPosition = Vector2.new(0, math.max(0, w.cards[id].hit.Position.Y.Offset - 70))
        end
    end)
    self.wearButton.Name = "Porter"
end

-- Ordinateur et telephone couche : liste a gauche. Telephone droit : liste en bas.
function Hud:placeWardrobes(tall, size)
    local k = self.base
    local edge = if tall then 20 else math.max(30, size.X * 0.06)
    local width, height = (size.X - 2 * edge) / k, (size.Y - 32) / k
    for name, w in self.wardrobes do
        local bag = name == "bag"
        w.frame.Size = UDim2.fromOffset(width, height)
        w.shadow.Rotation = if tall then 90 else 0
        local N = NumberSequenceKeypoint.new
        w.shadow.Transparency = NumberSequence.new(if tall then { N(0, 0.15), N(0.28, 1), N(0.42, 1), N(0.56, 0.04), N(1, 0.04) }
            elseif bag then { N(0, 0.04), N(0.42, 0.04), N(0.72, 0.8), N(1, 0.8) }
            else { N(0, 0.04), N(0.56, 0.04), N(0.82, 0.6), N(1, 0.6) })
        w.dash.Visible = width > 560
        w.note.Visible = not bag or width > 560
        w.note.Position = UDim2.fromOffset(if w.dash.Visible then 228 else 190, 0)
        local top = if tall then height * 0.4 else 58
        for _, tab in w.tabs do
            tab.label.Position = UDim2.fromOffset(tab.label.Position.X.Offset, top)
        end
        local wide = if tall then width else width * (if bag then 0.5 else 0.64)
        for _, shelf in w.shelves do
            shelf.Position = UDim2.fromOffset(0, top + 54)
            shelf.Size = UDim2.fromOffset(wide, height - top - 54 - (if bag then 74 else 0))
        end
        w.columns = if bag then 3 elseif tall then 1 else 2
        w.cell = (wide - 14 - (w.columns - 1) * 10) / w.columns
        if bag then
            self.wearBar.Size, self.wearBar.Position = UDim2.fromOffset(wide, 64), UDim2.fromOffset(0, height - 64)
        end
    end
end

function Hud:openTab(kind)
    self.tab = kind
    local worn = self.data and self.data[kind]
    self.picked[kind] = if worn and worn ~= "" then worn else nil
    for _, w in self.wardrobes do
        w.shelves[kind].CanvasPosition = Vector2.zero
    end
    self.actions.try(nil)
    self:drawItems()
end

-- "Cape" ou "Skin" quand on essaie des accessoires, sinon nil
function Hud:trying()
    return if self.screens.shop.Visible or self.screens.bag.Visible then self.tab else nil
end

function Hud:drawItems()
    local data = self.data
    if not (data and data.Owned) then
        return
    end
    for name, w in self.wardrobes do
        local bag = name == "bag"
        for kind, list in { Cape = self.cfg.CAPES, Skin = self.cfg.SKINS } do
            local on = self.tab == kind
            w.tabs[kind].label.TextColor3, w.tabs[kind].line.Visible = if on then WHITE else DIM, on
            w.shelves[kind].Visible = on
            local shown, mine = {}, 0
            for pass = 1, if bag then 2 else 1 do -- inventaire : ce qui est a toi d'abord
                for _, item in list do
                    local owned = self.cfg.owns(data, item.Id)
                    w.cards[item.Id].hit.Visible = if item.Gift then owned else not item.Creator or data.Creator == true
                    if w.cards[item.Id].hit.Visible and (not bag or owned == (pass == 1)) then
                        table.insert(shown, item)
                        mine += if owned then 1 else 0
                    end
                end
            end
            local high = if bag then 142 else 140
            for i, item in shown do
                local view, owned, worn = w.cards[item.Id], self.cfg.owns(data, item.Id), data[kind] == item.Id
                local picked = self.picked[kind] == item.Id
                view.hit.Size = UDim2.fromOffset(w.cell, high - 10)
                view.hit.Position = UDim2.fromOffset(2 + (i - 1) % w.columns * (w.cell + 10), 2 + (i - 1) // w.columns * high)
                view.hit.BackgroundColor3, view.edge.Enabled = if picked then TILE else LINE, picked
                if on and self.screens[name].Visible then
                    Preview.show(view, kind, item.Id)
                end
                if bag then
                    view.lock.Visible = not owned
                    view.picture.ImageColor3 = if owned then WHITE else C(150, 150, 160)
                    view.note.Text = if worn then "✓ Équipé" elseif owned then "✓ À toi" else Hud.format(item.Price) .. " pièces"
                else
                    local poor = not owned and data.Coins < item.Price
                    view.get.Text = if not owned then Hud.format(item.Price) .. " pièces" elseif not worn then "Mettre" elseif kind == "Cape" then "Enlever" else "Sur toi"
                    local off = worn and kind == "Cape"
                    local robux = view.price ~= nil and not owned
                    if view.robux then -- trois boutons plus fins : pieces, Robux, essayer
                        view.robux.Visible, view.robux.Text = robux, tostring(view.price) .. " Robux"
                        view.get.Position, view.get.Size = UDim2.fromOffset(134, if robux then 49 else 50), UDim2.new(1, -141, 0, if robux then 24 else 36)
                        view.try.Position, view.try.Size = UDim2.fromOffset(134, if robux then 101 else 89), UDim2.new(1, -141, 0, if robux then 24 else 34)
                        view.get.TextSize, view.try.TextSize = if robux then 17 else 20, if robux then 17 else 20
                    end
                    view.get.BackgroundColor3 = if off then ACCENT elseif poor or worn then C(90, 95, 108) else LIGHT
                    view.get.TextColor3 = if off then WHITE elseif poor or worn then C(201, 204, 213) else INK
                end
            end
            w.shelves[kind].CanvasSize = UDim2.fromOffset(0, math.ceil(#shown / w.columns) * high)
            if on then
                w.note.Text = if bag then mine .. " sur " .. #shown .. " à toi" else Hud.format(data.Coins) .. " pièces"
            end
        end
    end
    -- barre du bas de l'inventaire
    local id = self.tab and self.picked[self.tab]
    local item, b = id and self.cfg.item(id), self.wearButton
    b.Visible = item ~= nil
    self.wearName.Text = if item then item.Name else "Aucune cape"
    self.wearRare.Text = if item then (self.cfg.rarity(item)) else "Choisis-en une"
    if item then
        local worn = data[self.tab] == id
        b.Text = if not self.cfg.owns(data, id) then "Boutique" elseif not worn then "Équiper" elseif self.tab == "Cape" then "Enlever" else "✓ Équipé"
        b.BackgroundColor3, b.TextColor3 = if worn then C(35, 64, 47) else LIGHT, if worn then C(214, 245, 222) else INK
    end
end

-- Menu F2 du createur : chercher un pseudo, puis offrir ou reprendre ce qu'on veut
-- Meme style que la boutique : les joueurs a gauche, les cadeaux a droite
function Hud:buildAdmin()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.admin = root
    frame(root, UDim2.new(1, 0, 1, 120), UDim2.fromOffset(0, -120), nil, C(7, 8, 12)).BackgroundTransparency = 0.03
    local f = self:scaled(frame(root, UDim2.fromOffset(900, 560), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)))
    plain(f, "Menu Creator", 42, UDim2.fromOffset(240, 52), UDim2.new(), WHITE, true)
    local dash = frame(f, UDim2.fromOffset(24, 3), UDim2.fromOffset(240, 26), nil, ACCENT)
    self.adminNote = plain(f, "", 22, UDim2.fromOffset(400, 52), UDim2.fromOffset(278, 0), LIGHT, true)
    self.adminNote.TextTruncate = Enum.TextTruncate.AtEnd
    plain(f, "‹  Retour", 27, UDim2.fromOffset(110, 52), UDim2.new(1, -110, 0, 0), DIM, true, Enum.TextXAlignment.Right, function()
        self.actions.closeAdmin()
    end).Name = "Retour_admin"
    local box = frame(f, UDim2.fromOffset(200, 48), UDim2.new(), nil, LINE, 3)
    self.adminInput = make("TextBox", {
        Text = "", PlaceholderText = "Pseudo du joueur", TextSize = 22, FontFace = Font.new(CONDENSED), TextColor3 = WHITE, PlaceholderColor3 = DIM, ClearTextOnFocus = false,
        Size = UDim2.new(1, -28, 1, 0), Position = UDim2.fromOffset(14, 0), BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
    }, box)
    self.adminInput.FocusLost:Connect(function(enter)
        if enter then
            self:adminFind()
        end
    end)
    local search = flat(f, "Chercher", 21, UDim2.fromOffset(100, 48), UDim2.new(), TILE, LIGHT, function()
        self:adminFind()
    end)
    self.adminNames = {}
    for i = 1, 3 do
        local row = flat(f, "", 21, UDim2.fromOffset(200, 46), UDim2.new(), LINE, LIGHT, function()
            self:adminPick(self.adminFound[i])
        end)
        row.TextTruncate = Enum.TextTruncate.AtEnd
        self.adminNames[i] = { hit = row, mark = frame(row, UDim2.new(0, 4, 1, 0), UDim2.new(), nil, ACCENT) }
    end
    local coins = flat(f, "+1 000 pièces", 22, UDim2.fromOffset(200, 50), UDim2.new(), LIGHT, INK, function()
        self:adminGive("Coins", 1000)
    end)
    local a = { frame = f, dash = dash, box = box, search = search, coins = coins, tabs = {}, shelves = {}, lists = {} }
    self.adminParts, self.adminCards, self.adminFound = a, {}, {}
    for i, kind in { "Cape", "Skin" } do
        local tab = plain(f, kind .. "s", 25, UDim2.fromOffset(60, 44), UDim2.new(), DIM, true, nil, function()
            self:adminTab(kind)
        end)
        tab.Name = "Cadeaux_" .. kind
        a.tabs[kind] = { label = tab, x = (i - 1) * 84, line = frame(tab, UDim2.new(0, 56, 0, 3), UDim2.new(0, 0, 1, -5), nil, ACCENT) }
        local shelf = make("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = C(138, 143, 156),
            CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
        }, f)
        a.shelves[kind], a.lists[kind] = shelf, {}
        for _, item in if kind == "Cape" then self.cfg.CAPES else self.cfg.SKINS do
            if not item.Creator and item.Id ~= "ninja" then
                local rare, color = self.cfg.rarity(item)
                local hit = frame(shelf, UDim2.fromOffset(280, 130), UDim2.new(), nil, LINE, 3)
                local edge = make("UIStroke", { Thickness = 2, Color = LIGHT, Enabled = false }, hit)
                local _, picture, swatch = photo(hit, item, UDim2.fromOffset(116, 116), color)
                plain(hit, item.Name, 22, UDim2.new(1, -138, 0, 24), UDim2.fromOffset(134, 6), LIGHT, true).TextTruncate = Enum.TextTruncate.AtEnd
                plain(hit, rare, 17, UDim2.new(1, -138, 0, 18), UDim2.fromOffset(134, 29), Color3.fromHex(color):Lerp(WHITE, 0.4))
                local give = flat(hit, "Offrir", 20, UDim2.new(1, -141, 0, 36), UDim2.fromOffset(134, 87), LIGHT, INK, function()
                    self:adminGive(item.Id, not (self.adminGift and self.adminGift.Items[item.Id]))
                end)
                give.Name = "Offrir_" .. item.Id
                self.adminCards[item.Id] = { kind = kind, hit = hit, edge = edge, picture = picture, swatch = swatch, give = give }
                table.insert(a.lists[kind], item.Id)
            end
        end
    end
    self:adminTab("Cape")
end

function Hud:adminTab(kind)
    local a = self.adminParts
    for id, tab in a.tabs do
        tab.label.TextColor3, tab.line.Visible = if id == kind then WHITE else DIM, id == kind
        a.shelves[id].Visible = id == kind
    end
    a.shelves[kind].CanvasPosition = Vector2.zero
    if self.screens.admin.Visible then
        for _, id in a.lists[kind] do
            Preview.show(self.adminCards[id], kind, id)
        end
    end
    a.tab = kind
end

-- Ordinateur et telephone couche : joueurs a gauche. Telephone droit : joueurs en haut.
function Hud:placeAdmin(tall, size)
    local a, k = self.adminParts, self.base
    local edge = if tall then 20 else math.max(30, size.X * 0.06)
    local width, height = (size.X - 2 * edge) / k, (size.Y - 32) / k
    a.frame.Size = UDim2.fromOffset(width, height)
    a.dash.Visible = not tall
    self.adminNote.Position = UDim2.fromOffset(if tall then 0 else 278, if tall then 46 else 0)
    self.adminNote.Size = UDim2.fromOffset(if tall then width else width - 400, if tall then 30 else 52)
    local side = if tall then width else math.min(300, width * 0.34)
    local top = if tall then 84 else 64
    a.box.Position, a.box.Size = UDim2.fromOffset(0, top), UDim2.fromOffset(side - 110, 48)
    a.search.Position = UDim2.fromOffset(side - 100, top)
    for i, b in self.adminNames do
        if tall then
            local cell = (width - 16) / 3
            b.hit.Position, b.hit.Size = UDim2.fromOffset((i - 1) * (cell + 8), top + 58), UDim2.fromOffset(cell, 46)
        else
            b.hit.Position, b.hit.Size = UDim2.fromOffset(0, top + 58 + (i - 1) * 54), UDim2.fromOffset(side, 46)
        end
    end
    a.coins.Position = UDim2.fromOffset(0, if tall then top + 114 else height - 50)
    a.coins.Size = UDim2.fromOffset(side, 50)
    local left, y = if tall then 0 else side + 34, if tall then top + 172 else 58
    local wide = width - left
    local columns = if tall then 1 else math.max(1, math.floor((wide + 10) / 270))
    local cell = (wide - 14 - (columns - 1) * 10) / columns
    for kind, tab in a.tabs do
        tab.label.Position = UDim2.fromOffset(left + tab.x, y)
        a.shelves[kind].Position, a.shelves[kind].Size = UDim2.fromOffset(left, y + 54), UDim2.fromOffset(wide, height - y - 54)
        for i, id in a.lists[kind] do
            local hit = self.adminCards[id].hit
            hit.Position, hit.Size = UDim2.fromOffset(2 + (i - 1) % columns * (cell + 10), 2 + (i - 1) // columns * 140), UDim2.fromOffset(cell, 130)
        end
        a.shelves[kind].CanvasSize = UDim2.fromOffset(0, math.ceil(#a.lists[kind] / columns) * 140)
    end
end

function Hud:openAdmin()
    self:show("admin")
    self.adminInput.Text = ""
    self:adminTab(self.adminParts.tab)
    self:adminFind()
end

function Hud:drawAdmin(note)
    for i, b in self.adminNames do
        local found = self.adminFound[i]
        b.hit.Visible = found ~= nil
        if found then
            local picked = self.adminTarget ~= nil and self.adminTarget.Id == found.Id
            b.hit.Text, b.mark.Visible, b.hit.BackgroundColor3 = found.Name, picked, if picked then TILE else LINE
        end
    end
    for id, view in self.adminCards do
        local on = self.adminGift ~= nil and self.adminGift.Items[id] == true
        view.edge.Enabled, view.hit.BackgroundColor3 = on, if on then TILE else LINE
        view.give.Text = if on then "Reprendre" else "Offrir"
        view.give.BackgroundColor3, view.give.TextColor3 = if on then ACCENT else LIGHT, if on then WHITE else INK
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
        local name = if item then item.Name else "+" .. value .. " pièces"
        self:drawAdmin(if not gift then "Raté, réessaie" elseif value == false then name .. " : repris à " .. target.Name else name .. " : offert à " .. target.Name .. " !")
    end
end

-- Echanges : la liste des joueurs de la partie, puis la table (ce que je donne, ce que je recois,
-- et mes objets en dessous). Le serveur verifie tout.
function Hud:buildTrade()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.trade = root
    frame(root, UDim2.new(1, 0, 1, 120), UDim2.fromOffset(0, -120), nil, C(7, 8, 12)).BackgroundTransparency = 0.03
    local f = self:scaled(frame(root, UDim2.fromOffset(900, 560), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)))
    plain(f, "Échanges", 42, UDim2.fromOffset(190, 52), UDim2.new(), WHITE, true)
    local dash = frame(f, UDim2.fromOffset(24, 3), UDim2.fromOffset(190, 26), nil, ACCENT)
    local note = plain(f, "", 24, UDim2.fromOffset(400, 52), UDim2.fromOffset(228, 0), LIGHT, true)
    note.TextTruncate = Enum.TextTruncate.AtEnd
    plain(f, "‹  Retour", 27, UDim2.fromOffset(110, 52), UDim2.new(1, -110, 0, 0), DIM, true, Enum.TextXAlignment.Right, function()
        self.actions.menu()
    end).Name = "Retour_trade"
    local function scroll(parent)
        return make("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = C(138, 143, 156),
            CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
        }, parent)
    end
    local t = { frame = f, dash = dash, note = note, panels = {}, cards = {}, rows = {} }
    self.tradeParts, self.tradePlayers, self.tradeOffer, self.tradePending, self.tradeLock = t, {}, { Items = {}, Coins = 0 }, 0, 0

    -- 1. choisir un joueur
    t.lobby = frame(f, UDim2.fromScale(1, 1), UDim2.new())
    t.people = scroll(t.lobby)
    t.alone = plain(t.lobby, "Personne d'autre dans la partie pour l'instant.", 24, UDim2.new(1, 0, 0, 40), UDim2.fromOffset(0, 76), DIM)

    -- 2. la table
    t.table = frame(f, UDim2.fromScale(1, 1), UDim2.new())
    for i, name in { "mine", "theirs" } do
        local p = frame(t.table, UDim2.new(), UDim2.new(), nil, LINE, 3)
        t.panels[name] = {
            frame = p, edge = make("UIStroke", { Thickness = 2, Color = C(70, 208, 82), Enabled = false }, p),
            title = plain(p, if i == 1 then "Tu donnes" else "Tu reçois", 23, UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 7), LIGHT, true),
            coins = plain(p, "", 22, UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 7), C(255, 200, 70), true, Enum.TextXAlignment.Right),
            slots = frame(p, UDim2.new(1, -20, 1, -50), UDim2.fromOffset(10, 42)),
            tiles = {},
        }
    end
    t.mine = plain(t.table, "Mes objets", 24, UDim2.fromOffset(120, 42), UDim2.new(), LIGHT, true)
    t.coins = frame(t.table, UDim2.fromOffset(330, 42), UDim2.new())
    plain(t.coins, "Pièces", 22, UDim2.fromOffset(62, 42), UDim2.new(), DIM, true)
    for i, step in { -100, 100, 1000 } do
        flat(t.coins, if step < 0 then "−100" else "+" .. Hud.format(step), 20, UDim2.fromOffset(82, 42), UDim2.fromOffset(66 + (i - 1) * 89, 0), TILE, LIGHT, function()
            local offer = self.tradeOffer
            self:tradeSend(offer.Items, math.clamp(offer.Coins + step, 0, self.data.Coins))
        end).Name = "TradePieces_" .. step
    end
    t.shelf = scroll(t.table)
    t.none = plain(t.table, "Achète un skin ou une cape pour pouvoir l'échanger.", 21, UDim2.fromOffset(460, 40), UDim2.new(), DIM)
    for kind, list in { Cape = self.cfg.CAPES, Skin = self.cfg.SKINS } do
        for _, item in list do
            if not item.Creator and not item.Gift and item.Price > 0 then
                local hit, view = self:tradeTile(t.shelf, item, function()
                    self:tradeToggle(item.Id)
                end)
                hit.Name = "Trade_" .. item.Id
                view.edge = make("UIStroke", { Thickness = 2, Color = LIGHT, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hit)
                view.kind = kind
                t.cards[item.Id] = view
            end
        end
    end
    t.status = plain(t.table, "", 21, UDim2.fromOffset(300, 58), UDim2.new(), LIGHT, true)
    t.status.TextWrapped = true
    t.accept = flat(t.table, "J'accepte", 26, UDim2.fromOffset(240, 58), UDim2.new(), LIGHT, INK, function()
        local trade = self.trade
        if trade and os.clock() >= self.tradeLock then
            self.actions.trade("accept", not trade.ReadyMine, trade.Version)
        end
    end)
    t.accept.Name = "TradeAccepter"

    -- invitation recue : visible dans les menus, jamais pendant la course
    local box = self:scaled(frame(self.gui, UDim2.fromOffset(470, 104), UDim2.new(0.5, 0, 0, 14), Vector2.new(0.5, 0), DARK, 4))
    box.ZIndex, box.Visible = 8, false
    make("UIStroke", { Thickness = 2, Color = LIGHT }, box)
    frame(box, UDim2.new(0, 5, 1, 0), UDim2.new(), nil, ACCENT)
    self.inviteBox, self.inviteText = box, plain(box, "", 23, UDim2.new(1, -36, 0, 34), UDim2.fromOffset(20, 8), LIGHT, true)
    self.inviteText.TextTruncate = Enum.TextTruncate.AtEnd
    for i, name in { "Accepter", "Refuser" } do
        flat(box, name, 21, UDim2.fromOffset(210, 44), UDim2.fromOffset(20 + (i - 1) * 220, 48), if i == 1 then LIGHT else TILE, if i == 1 then INK else LIGHT, function()
            local invite = self.invite
            self.invite = nil
            self:drawInvite()
            if invite then
                local problem = self.actions.trade("answer", invite.Id, i == 1)
                if problem then
                    self:toast(problem)
                end
            end
        end).Name = "Invite_" .. name
    end
    self:drawTrade()
end

-- Case d'un objet : image, et son nom en bas
function Hud:tradeTile(parent, item, onClick)
    local _, color = self.cfg.rarity(item)
    local hit = flat(parent, "", 18, UDim2.fromOffset(100, 110), UDim2.new(), if onClick then LINE else TILE, LIGHT, onClick or function() end)
    hit.AutoButtonColor = false
    local box, picture, swatch = photo(hit, item, UDim2.new(1, -14, 1, -36), color)
    box:FindFirstChildWhichIsA("TextLabel").Visible = false
    picture.Size = UDim2.fromOffset(74, 81)
    local name = plain(hit, item.Name, 16, UDim2.new(1, -12, 0, 22), UDim2.new(0, 7, 1, -25), LIGHT, true)
    name.TextTruncate = Enum.TextTruncate.AtEnd
    return hit, { hit = hit, picture = picture, swatch = swatch, name = name }
end

-- Envoie mon offre ; l'ecran suit la reponse du serveur
function Hud:tradeSend(items, coins)
    if not self.trade then
        return
    end
    self.tradeOffer = { Items = items, Coins = coins }
    self.tradePending += 1
    self:drawTrade()
    self.actions.trade("offer", items, coins)
    self.tradePending -= 1
    if self.tradePending == 0 and self.trade then
        self.tradeOffer = { Items = self.trade.Mine.Items, Coins = self.trade.Mine.Coins }
        self:drawTrade()
    end
end

function Hud:tradeToggle(id)
    local items = table.clone(self.tradeOffer.Items)
    local at = table.find(items, id)
    if at then
        table.remove(items, at)
    elseif #items < Trade.MAX_ITEMS and not self.trade.Has[id] then
        table.insert(items, id)
    else
        return
    end
    self:tradeSend(items, self.tradeOffer.Coins)
end

-- Nouvelles du serveur : etat de l'echange
function Hud:setTrade(trade)
    local old = self.trade
    self.trade = trade
    if not old then
        self.tradeOffer, self.tradePending, self.tradeLock = { Items = {}, Coins = 0 }, 0, 0
        self.invite = nil
        self.tradeParts.shelf.CanvasPosition = Vector2.zero
        self:show("trade")
    elseif old.Theirs.Coins ~= trade.Theirs.Coins or table.concat(old.Theirs.Items, ",") ~= table.concat(trade.Theirs.Items, ",") then
        self.tradeLock = os.clock() + 1.5 -- son offre vient de changer : le temps de regarder avant d'accepter
    end
    if self.tradePending == 0 then
        self.tradeOffer = { Items = trade.Mine.Items, Coins = trade.Mine.Coins }
    end
    self.tradeEnd = if trade.ReadyMine and trade.ReadyTheirs then os.clock() + Trade.COUNTDOWN else nil
    self:drawTrade()
end

function Hud:closeTrade(text)
    self.trade = nil
    if self.screens.trade.Visible then
        self:openTrade(text)
    elseif text then
        self:toast(text)
    end
end

function Hud:openTrade(text)
    self:show("trade")
    self.tradePlayers = {}
    self:drawTrade(text or "Recherche...")
    local list = self.actions.trade("list") or {}
    if not self.trade and self.screens.trade.Visible then
        self.tradePlayers = list
        self:drawTrade(text)
    end
end

function Hud:drawInvite()
    local invite = self.invite
    if invite and os.clock() > invite.limit then
        self.invite, invite = nil, nil
    end
    local free = not (self.screens.run.Visible or self.screens.intro.Visible or self.screens.admin.Visible) and self.trade == nil
    self.inviteBox.Visible = invite ~= nil and free
    if invite then
        self.inviteText.Text = invite.Name .. " veut faire un échange"
    end
end

-- Texte du bas et bouton : suit le compte a rebours
function Hud:drawTradeBar()
    local t, trade = self.tradeParts, self.trade
    if not trade then
        return
    end
    local empty = function(offer)
        return #offer.Items == 0 and offer.Coins == 0
    end
    local locked = os.clock() < self.tradeLock
    local nothing = empty(trade.Mine) and empty(trade.Theirs)
    local text
    if self.tradeEnd then
        text = "Échange dans " .. math.max(1, math.ceil(self.tradeEnd - os.clock())) .. "..."
    elseif locked then
        text = "Son offre a changé : regarde bien"
    elseif trade.ReadyMine then
        text = "On attend " .. trade.Name
    elseif nothing then
        text = "Touche tes objets pour les proposer"
    elseif empty(trade.Theirs) then
        text = "Attention : tu ne reçois rien"
    elseif trade.ReadyTheirs then
        text = trade.Name .. " accepte. À toi !"
    else
        text = "D'accord tous les deux ?"
    end
    t.status.Text = text
    t.accept.Text = if trade.ReadyMine then "Attends !" else "J'accepte"
    local off = locked or nothing
    t.accept.BackgroundColor3 = if off then C(90, 95, 108) elseif trade.ReadyMine then ACCENT else LIGHT
    t.accept.TextColor3 = if off then C(201, 204, 213) elseif trade.ReadyMine then WHITE else INK
end

function Hud:drawTrade(text)
    local t, trade = self.tradeParts, self.trade
    t.lobby.Visible, t.table.Visible = trade == nil, trade ~= nil
    t.note.Text = if trade then "avec " .. trade.Name else text or "Choisis un joueur"
    if not trade then
        for _, row in t.rows do
            row:Destroy()
        end
        t.rows = {}
        for i, other in self.tradePlayers do
            local row = frame(t.people, UDim2.new(1, -14, 0, 62), UDim2.fromOffset(2, (i - 1) * 70), nil, LINE, 3)
            plain(row, other.Name, 25, UDim2.new(1, -190, 1, 0), UDim2.fromOffset(18, 0), LIGHT, true).TextTruncate = Enum.TextTruncate.AtEnd
            local off = other.Busy or other.Asked
            flat(row, if other.Busy then "En échange" elseif other.Asked then "Invité" elseif other.Asks then "Accepter" else "Inviter", 21, UDim2.fromOffset(150, 44), UDim2.new(1, -159, 0, 9),
                if off then TILE else LIGHT, if off then DIM else INK, function()
                    if not off then
                        self:openTrade(self.actions.trade("invite", other.Id))
                    end
                end).Name = "Inviter_" .. other.Id
            t.rows[i] = row
        end
        t.people.CanvasSize = UDim2.fromOffset(0, #self.tradePlayers * 70)
        t.alone.Visible = #self.tradePlayers == 0 and text ~= "Recherche..."
        return
    end
    for name, offer in { mine = self.tradeOffer, theirs = trade.Theirs } do
        local p, ready = t.panels[name], if name == "mine" then trade.ReadyMine else trade.ReadyTheirs
        p.edge.Enabled = ready
        p.title.Text = (if name == "mine" then "Tu donnes" else "Tu reçois") .. (if ready then "  ✓" else "")
        p.coins.Text = if offer.Coins > 0 then Hud.format(offer.Coins) .. " pièces" else ""
        for id, view in p.tiles do
            view.hit.Visible = table.find(offer.Items, id) ~= nil
        end
        for i, id in offer.Items do
            local item, kind = self.cfg.item(id)
            local view = p.tiles[id]
            if not view then -- une case par objet, gardee pour la prochaine fois
                local _
                _, view = self:tradeTile(p.slots, item, if name == "mine" then function()
                    self:tradeToggle(id)
                end else nil)
                view.hit.BackgroundColor3 = TILE
                p.tiles[id] = view
                Preview.show(view, kind, id)
            end
            view.hit.Size = UDim2.fromOffset(t.slotWide - 8, t.slotHigh - 6)
            view.hit.Position = UDim2.fromOffset((i - 1) % t.slotColumns * t.slotWide, (i - 1) // t.slotColumns * t.slotHigh)
        end
    end
    local n = 0
    for _, list in { self.cfg.SKINS, self.cfg.CAPES } do
        for _, item in list do
            local view = t.cards[item.Id]
            if view then
                local mine, has = Trade.allowed(self.cfg, self.data, item.Id), trade.Has[item.Id]
                view.hit.Visible = mine
                if mine then
                    local on = table.find(self.tradeOffer.Items, item.Id) ~= nil
                    view.hit.Position = UDim2.fromOffset(2 + n % t.columns * (t.cell + 8), 2 + n // t.columns * 118)
                    view.hit.Size = UDim2.fromOffset(t.cell, 110)
                    view.edge.Enabled, view.hit.BackgroundColor3 = on, if on then TILE else LINE
                    view.name.Text, view.picture.ImageColor3 = if has then "Déjà à lui" else item.Name, if has then C(90, 90, 100) else WHITE
                    n += 1
                    Preview.show(view, view.kind, item.Id)
                end
            end
        end
    end
    t.none.Visible = n == 0
    t.shelf.CanvasSize = UDim2.fromOffset(0, math.ceil(n / t.columns) * 118)
    self:drawTradeBar()
end

function Hud:placeTrade(tall, size)
    local t, k = self.tradeParts, self.base
    local edge = if tall then 20 else math.max(30, size.X * 0.06)
    local width, height = (size.X - 2 * edge) / k, (size.Y - 32) / k
    t.frame.Size = UDim2.fromOffset(width, height)
    t.dash.Visible = not tall
    t.note.Position, t.note.Size = UDim2.fromOffset(if tall then 0 else 228, if tall then 46 else 0), UDim2.fromOffset(if tall then width else width - 350, if tall then 30 else 52)
    local top = if tall then 88 else 64
    t.people.Position, t.people.Size = UDim2.fromOffset(0, top), UDim2.fromOffset(math.min(width, 620), height - top)
    t.alone.Position = UDim2.fromOffset(0, top)
    local half, high = (width - 12) / 2, if tall then 270 else 164
    t.slotColumns = if tall then 2 else 4
    t.slotWide, t.slotHigh = (half - 12) / t.slotColumns, if tall then 110 else 116
    t.panels.mine.frame.Position, t.panels.theirs.frame.Position = UDim2.fromOffset(0, top), UDim2.fromOffset(half + 12, top)
    for _, p in t.panels do
        p.frame.Size = UDim2.fromOffset(half, high)
    end
    local y = top + high + 12
    t.mine.Position, t.coins.Position = UDim2.fromOffset(0, y), UDim2.fromOffset(width - 330, y)
    t.columns = math.max(3, math.floor(width / 128))
    t.cell = (width - 14 - (t.columns - 1) * 8) / t.columns
    t.shelf.Position, t.shelf.Size = UDim2.fromOffset(0, y + 50), UDim2.fromOffset(width, height - y - 50 - 70)
    t.none.Position = UDim2.fromOffset(0, y + 50)
    t.accept.Position = UDim2.fromOffset(width - 240, height - 58)
    t.status.Position, t.status.Size = UDim2.fromOffset(0, height - 58), UDim2.fromOffset(width - 256, 58)
    if self.data then
        self:drawTrade()
    end
end

-- Petit message en haut de l'ecran, dans n'importe quel menu
-- Message en haut, dans le style de la boutique ; avec un objet, son image est a gauche
function Hud:toast(text, item, kind)
    local function close(box)
        if self.toastBox == box then
            self.toastBox = nil
            table.remove(self.scales, table.find(self.scales, box.item))
            box.frame:Destroy()
        end
    end
    if self.toastBox then
        close(self.toastBox)
    end
    local small = kind ~= nil -- cadeau : petite carte
    local wide, high, left = if small then 290 else 470, if small then 54 else 62, if item then 62 else 22
    local y = if self.inviteBox.Visible then 128 else 14 -- sous une invitation
    local f, scale = self:scaled(frame(self.gui, UDim2.fromOffset(wide, high), UDim2.new(0.5, 0, 0, y), Vector2.new(0.5, 0), DARK, 4))
    f.Name, f.ZIndex = "Message", 9
    make("UIStroke", { Thickness = 2, Color = LIGHT }, f)
    local color = ACCENT
    if item then
        local _, rare = self.cfg.rarity(item)
        color = Color3.fromHex(rare)
        local box, picture, swatch = photo(f, item, UDim2.fromOffset(44, 44), rare)
        box.Position = UDim2.fromOffset(11, 5)
        box:FindFirstChildWhichIsA("TextLabel").Visible = false
        picture.Size = UDim2.fromOffset(40, 44)
        Preview.show({ picture = picture, swatch = swatch }, kind, item.Id)
    end
    frame(f, UDim2.new(0, 5, 1, 0), UDim2.new(), nil, color)
    local words = plain(f, text, if small then 18 else 25, UDim2.new(1, -left - 10, 1, 0), UDim2.fromOffset(left, 0), LIGHT, true)
    words.TextWrapped = true
    local box = { frame = f, item = scale }
    self.toastBox = box
    bounce(scale, 0.85)
    task.delay(5, close, box)
end

-- Cadeaux du createur : montres un par un, et jamais pendant une course
function Hud:gift(news)
    table.move(news, 1, #news, #self.gifts + 1, self.gifts)
end

function Hud:drawGift()
    if self.toastBox or self.screens.run.Visible or self.screens.intro.Visible then
        return
    end
    local what = table.remove(self.gifts, 1)
    local item, kind
    if type(what) == "string" then
        item, kind = self.cfg.item(what)
    end
    local name = if item then item.Short or item.Name else Hud.format(what) .. " pièces"
    self:toast(self.cfg.CREATOR_NAME .. " has sent you " .. name, item, kind or "Coins")
    self.actions.giftSound()
end

-- Classement : plein ecran, sombre. Onglets a gauche (appareil) et a droite (mode),
-- une ligne par joueur, et la mienne toujours visible en bas.
local DEVICES = { { Id = "tous", Name = "Tous" }, { Id = "mobile", Name = "Mobile" }, { Id = "pc", Name = "PC" } }
local WIDTHS = { tous = 48, mobile = 69, pc = 30, normal = 73, lave = 109, blitz = 46, impossible = 110 } -- largeur des onglets

local function boardLine(parent, height, color)
    local line = frame(parent, UDim2.new(1, 0, 0, height), UDim2.new(), nil, color, 3)
    local middle = UDim2.new(0, 60, 1, 0)
    return {
        frame = line,
        bar = frame(line, UDim2.new(0, 5, 1, 0), UDim2.new(), nil, WHITE),
        rank = plain(line, "", 24, middle, UDim2.fromOffset(18, 0), DIM),
        name = plain(line, "", 24, UDim2.new(1, -220, 1, 0), UDim2.fromOffset(72, 0), LIGHT),
        score = plain(line, "", 24, UDim2.new(0, 130, 1, 0), UDim2.new(1, -150, 0, 0), LIGHT, true, Enum.TextXAlignment.Right),
    }
end

function Hud:buildBoard()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.board = root
    -- le fond passe aussi sous la barre de Roblox
    local back = frame(root, UDim2.new(1, 0, 1, 120), UDim2.fromOffset(0, -120), nil, C(7, 8, 12))
    back.BackgroundTransparency, back.Active = 0.04, true
    self.boardWord = plain(root, "", 200, UDim2.fromScale(1, 1), UDim2.new(), WHITE, true, Enum.TextXAlignment.Center)
    self.boardWord.TextTransparency = 0.97

    local f = self:scaled(frame(root, UDim2.fromOffset(900, 560), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)))
    self.boardFrame = f
    plain(f, "Classement", 42, UDim2.fromOffset(210, 52), UDim2.new(), WHITE, true)
    self.boardHint = frame(f, UDim2.fromOffset(400, 52), UDim2.fromOffset(216, 0))
    frame(self.boardHint, UDim2.fromOffset(24, 3), UDim2.fromOffset(0, 26), nil, ACCENT)
    plain(self.boardHint, "Le plus longtemps sans toucher une pièce", 21, UDim2.fromOffset(370, 52), UDim2.fromOffset(38, 0), DIM)
    plain(f, "‹  Retour", 27, UDim2.fromOffset(110, 52), UDim2.new(1, -110, 0, 0), DIM, true, Enum.TextXAlignment.Right, function()
        self:show("menu")
    end)

    self.boardDevice, self.boardMode = "tous", "normal"
    self.boardTabs = {}
    local function tabs(list, onClick)
        local shelf = make("ScrollingFrame", {
            BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, ScrollingDirection = Enum.ScrollingDirection.X,
        }, f)
        local x = 0
        for _, item in list do
            local width = WIDTHS[item.Id] or 110
            local tab = plain(shelf, item.Name, 25, UDim2.fromOffset(width, 44), UDim2.fromOffset(x, 0), DIM, true, nil, function()
                onClick(item.Id)
            end)
            x += width + 24
            table.insert(self.boardTabs, { label = tab, id = item.Id, line = frame(tab, UDim2.new(1, 0, 0, 3), UDim2.new(0, 0, 1, -5), nil, ACCENT) })
        end
        shelf.CanvasSize = UDim2.fromOffset(x - 24, 0)
        return shelf
    end
    self.deviceTabs = tabs(DEVICES, function(id)
        self.boardDevice = id
        self:drawBoard()
    end)
    self.modeTabs = tabs(self.cfg.MODES, function(id)
        self:loadBoard(id)
    end)

    self.boardList = make("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = C(138, 143, 156),
        CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y,
    }, f)
    self.boardLines = {}
    self.boardNote = plain(f, "", 24, UDim2.new(1, 0, 0, 44), UDim2.new(), DIM)
    self.boardMe = boardLine(f, 50, MINE)
    self.boardMe.bar.Visible = false
    self.boardMe.name.Text = "Toi"
end

-- Ordinateur et telephone couche : onglets sur une ligne. Telephone droit : sur deux.
function Hud:placeBoard(tall, size)
    local k = self.base
    local edge = if tall then 20 else math.max(30, size.X * 0.08)
    local width, height = (size.X - 2 * edge) / k, (size.Y - 32) / k
    self.boardFrame.Size = UDim2.fromOffset(width, height)
    self.boardHint.Visible = width > 740
    local modes = 587 -- largeur des onglets de mode
    self.deviceTabs.Size, self.deviceTabs.Position = UDim2.fromOffset(194, 44), UDim2.fromOffset(0, 58)
    local top = if tall then 158 else 114
    if tall then
        self.modeTabs.Size, self.modeTabs.Position = UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 102)
    else
        local room = math.min(modes, width - 230)
        self.modeTabs.Size, self.modeTabs.Position = UDim2.fromOffset(room, 44), UDim2.new(1, -room, 0, 58)
    end
    self.boardList.Position, self.boardList.Size = UDim2.fromOffset(0, top), UDim2.new(1, 0, 1, -top - 58)
    self.boardNote.Position = UDim2.fromOffset(0, top)
    self.boardMe.frame.Size, self.boardMe.frame.Position = UDim2.new(1, -14, 0, 50), UDim2.new(0, 0, 1, -50)
    self.boardWord.TextSize = math.min(size.X * 0.24, 100) -- 100 : le maximum de Roblox
end

function Hud:loadBoard(id)
    self.boardMode, self.boardRows = id, nil
    self:drawBoard()
    local rows = self.actions.leaderboard(id)
    if self.boardMode == id then -- sinon, un autre onglet est deja ouvert
        self.boardRows = rows
        self:drawBoard()
    end
end

function Hud:drawBoard()
    for _, tab in self.boardTabs do
        local on = tab.id == self.boardDevice or tab.id == self.boardMode
        tab.label.TextColor3, tab.line.Visible = if on then WHITE else DIM, on
    end
    self.boardWord.Text = string.upper(self.cfg.mode(self.boardMode).Name)
    local me, mine, count = game:GetService("Players").LocalPlayer.UserId, nil, 0
    for _, entry in self.boardRows or {} do
        if self.boardDevice ~= "tous" and entry.Device ~= self.boardDevice then
            continue
        end
        count += 1
        if entry.Id == me then
            mine = { rank = count, score = entry.Score }
        end
        if count <= 50 then
            local line = self.boardLines[count]
            if not line then
                line = boardLine(self.boardList, if count == 1 then 58 else 50, LINE)
                line.frame.Size = UDim2.new(1, -14, 0, if count == 1 then 58 else 50)
                line.frame.Position = UDim2.fromOffset(0, if count == 1 then 0 else 65 + (count - 2) * 57)
                self.boardLines[count] = line
            end
            local first, podium = count == 1, count <= 3
            line.frame.Visible = true
            line.frame.BackgroundColor3 = if first then C(214, 215, 218) elseif entry.Id == me then MINE else LINE
            line.bar.Visible = count == 2 or count == 3
            line.bar.BackgroundColor3 = if count == 2 then C(180, 195, 230) else C(200, 125, 65)
            line.rank.Text, line.name.Text = tostring(count), (if entry.Creator then "👑 " else "") .. entry.Name
            line.score.Text = self.cfg.formatTime(entry.Score)
            line.rank.TextColor3 = if first then INK elseif podium then LIGHT else DIM
            line.name.TextColor3, line.score.TextColor3 = if first then INK else LIGHT, if first then INK else LIGHT
            local weight = Font.new(CONDENSED, if podium then Enum.FontWeight.Bold else Enum.FontWeight.Regular)
            line.rank.FontFace, line.name.FontFace = weight, weight
        end
    end
    self.boardList.CanvasSize = UDim2.fromOffset(0, 8 + 57 * math.min(count, 50))
    for i = count + 1, #self.boardLines do
        self.boardLines[i].frame.Visible = false
    end
    self.boardNote.Text = if not self.boardRows then "Chargement…" elseif count == 0 then "Personne pour l'instant. Sois le premier !" else ""
    self.boardMe.rank.Text = if mine then tostring(mine.rank) else "–"
    self.boardMe.score.Text = if mine then self.cfg.formatTime(mine.score) else "–"
end

-- Fin de partie : meme style que la boutique
function Hud:buildOver()
    local root = frame(self.gui, UDim2.fromScale(1, 1), UDim2.new())
    self.screens.over = root
    local shadow = make("UIGradient", {}, frame(root, UDim2.new(1, 0, 1, 120), UDim2.fromOffset(0, -120), nil, C(7, 8, 12)))
    local f = self:scaled(frame(root, UDim2.fromOffset(420, 400), UDim2.new()))
    self.overTitle = plain(f, "Terminé", 44, UDim2.new(1, 0, 0, 48), UDim2.new(), WHITE, true)
    frame(f, UDim2.fromOffset(24, 3), UDim2.fromOffset(0, 65), nil, ACCENT)
    self.overMode = plain(f, "", 22, UDim2.new(1, -38, 0, 30), UDim2.fromOffset(38, 51), DIM)
    self.overScore = plain(f, "", 106, UDim2.new(1, 0, 0, 120), UDim2.fromOffset(0, 84), WHITE, true)
    local tiles = {}
    for i, name in { "Pièces gagnées", "Record" } do
        local tile = frame(f, UDim2.new(0.5, -5, 0, 86), UDim2.new(0.5 * (i - 1), 5 * (i - 1), 0, 214), nil, LINE, 3)
        local line = frame(tile, UDim2.new(1, 0, 0, 3), UDim2.new(0, 0, 1, -3), nil, if i == 1 then C(255, 168, 30) else C(44, 156, 255))
        tiles[i] = { title = plain(tile, name, 19, UDim2.new(1, -28, 0, 24), UDim2.fromOffset(14, 9), DIM), line = line, edge = make("UIStroke", { Thickness = 2, Color = LIGHT, Enabled = false }, tile) }
        tiles[i].value = plain(tile, "", 34, UDim2.new(1, -28, 0, 42), UDim2.fromOffset(if i == 1 then 46 else 14, 34), LIGHT, true)
        if i == 1 then
            coin(tile, 24, UDim2.fromOffset(26, 56))
        end
    end
    self.overInfo, self.overBest = tiles[1].value, tiles[2]
    flat(f, "Rejouer", 28, UDim2.fromOffset(260, 64), UDim2.fromOffset(0, 324), LIGHT, INK, self.actions.play)
    flat(f, "Menu", 28, UDim2.fromOffset(150, 64), UDim2.fromOffset(270, 324), TILE, LIGHT, self.actions.menu)
    self.overParts = { frame = f, shadow = shadow }
end

-- A gauche sur un ordinateur, en bas sur un telephone
function Hud:placeOver(tall, size)
    local f, shadow = self.overParts.frame, self.overParts.shadow
    local N = NumberSequenceKeypoint.new
    shadow.Rotation = if tall then 90 else 0
    shadow.Transparency = NumberSequence.new(if tall then { N(0, 0.75), N(0.35, 0.75), N(0.64, 0.04), N(1, 0.04) } else { N(0, 0.04), N(0.3, 0.04), N(0.62, 0.6), N(1, 0.75) })
    f.AnchorPoint = if tall then Vector2.new(0.5, 1) else Vector2.new(0, 0.5)
    f.Position = if tall then UDim2.new(0.5, 0, 1, -24) else UDim2.new(0, math.max(30, size.X * 0.06), 0.5, 0)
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
    if self:trying() and name ~= "shop" and name ~= "bag" then
        self.actions.try(nil) -- remet la tenue choisie
    end
    if self.trade and name ~= "trade" then
        self.trade = nil
        task.spawn(self.actions.trade, "cancel") -- sortir de l'ecran annule l'echange
    end
    for id, screen in self.screens do
        screen.Visible = id == name or (id == "run" and (name == "pause"))
    end
    if self.popups[name] then
        bounce(self.popups[name], 0.7) -- la fenetre arrive en rebondissant
    end
    self:drawInvite()
    if self.toastBox and name == "run" then
        self.toastBox.frame.Visible = false -- aucun texte pendant la course
    end
end

function Hud:showOver(sim)
    local hundredths = math.floor(sim.clean * 100)
    self.overTitle.Text = if sim.deathReason == "lava" then "Dans la lave" else "Terminé"
    self.overScore.Text = self.cfg.formatTime(hundredths)
    self.overInfo.Text = "+" .. Hud.format(hundredths * self.cfg.COINS_PER_SECOND // 100)
    self.overMode.Text = self.cfg.mode(self.modeId).Name
    self.overBest.value.Text = "" -- rempli par setRecord, quand le serveur a repondu
    self.overBest.title.Text, self.overBest.edge.Enabled = "Record", false
    self:show("over")
end

-- Allume ou eteint une touche affichee
function Hud:lightKey(name, on)
    local cap = self.keys[name]
    cap.BackgroundColor3, cap.BackgroundTransparency = if on then WHITE else C(26, 20, 32), if on then 0 else 0.28
    cap.TextColor3 = if on then C(20, 16, 26) else WHITE
end

function Hud:setRecord(isRecord, best)
    self.overBest.value.Text = self.cfg.formatTime(best)
    self.overBest.title.Text = if isRecord then "Nouveau record !" else "Record"
    self.overBest.title.TextColor3 = if isRecord then WHITE else DIM
    self.overBest.line.BackgroundColor3 = if isRecord then ACCENT else C(44, 156, 255)
    self.overBest.edge.Enabled = isRecord
end

function Hud:setState(data)
    self.data = data
    self.creatorButton.Visible = data.Creator == true
    self.resize()
    self:drawItems()
    self.wallet.Text = Hud.format(data.Coins)
    self:drawRecord()
end

return Hud
