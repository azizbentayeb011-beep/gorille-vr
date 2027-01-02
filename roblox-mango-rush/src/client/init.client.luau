--[[
    COIN RUNNER - client
    Relie la logique (Sim), le decor (World), le coureur (Runner), l'interface
    (Hud), les commandes et la camera.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")

local shared = ReplicatedStorage:WaitForChild("CoinRunner")
local Config = require(shared:WaitForChild("Config"))
local Sim = require(shared:WaitForChild("Sim"))
local World = require(script:WaitForChild("World"))
local Runner = require(script:WaitForChild("Runner"))
local Hud = require(script:WaitForChild("Hud"))
local Intro = require(script:WaitForChild("Intro"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("CoinRemotes")

-- avance la barre de l'ecran de chargement (voir src/first)
local function progress(part)
    player:SetAttribute("CoinLoading", part)
end
progress(0.15)

local mode = "menu" -- "menu" (aussi pendant le chargement), "intro", "run", "pause", "over"
local intro -- le film en cours, seulement la toute premiere fois
local state = { Coins = 0, BestTime = 0 }
local hud

local modeId = "normal" -- mode de jeu choisi a l'accueil

-- id : mode de jeu ; l'accueil et le film sont toujours sur la piste normale
local function newSim(id)
    local rng = Random.new()
    return Sim.new(Config.mode(id or "normal"), {
        rng = function()
            return rng:NextNumber() * 0.999999 -- toujours < 1
        end,
    })
end

local sim = newSim()
local world = World.new(Config, sim, UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled, function(part)
    progress(0.15 + 0.5 * part)
end)
local runner = Runner.new(world.folder)

-- ===== Sons (fournis avec Roblox) =====
local sounds = {}
for name, info in {
    coin = { "rbxasset://sounds/electronicpingshort.wav", 0.22 },
    shine = { "rbxasset://sounds/electronicpingshort.wav", 0.1 }, -- la note aigue du tintement
    land = { "rbxasset://sounds/action_jump_land.mp3", 0.12 },
    steps = { "rbxasset://sounds/action_footsteps_plastic.mp3", 0.65 },
    jump = { "rbxasset://sounds/action_jump.mp3", 0.3 },
    roll = { "rbxasset://sounds/swoosh.wav", 0.25 },
    power = { "rbxasset://sounds/electronicpingshort.wav", 0.25 },
    hit = { "rbxasset://sounds/collide.wav", 0.8 },
} do
    local sound = Instance.new("Sound")
    sound.SoundId, sound.Volume = info[1], info[2]
    sound.Parent = SoundService
    sounds[name] = sound
end

for _, name in { "coin", "shine", "power" } do -- metal leger : on coupe les graves
    local eq = Instance.new("EqualizerSoundEffect")
    eq.LowGain, eq.MidGain, eq.HighGain = -40, -4, 2
    eq.Parent = sounds[name]
end
sounds.steps.Looped = true -- bruits de pas, allumes seulement quand il court au sol

-- Tes propres sons remplacent ceux de Roblox : par leur numero (Config.SOUND_IDS), ou simplement
-- en posant les fichiers du dossier "sons" dans SoundService, avec leur nom d'origine (piece, pas1, saut2...)
local custom = {}
local FILES = { piece = "coin", pas = "steps", bois = "roof", saut = "jump", chute = "land", glisse = "roll" }
for name, ids in Config.SOUND_IDS do
    custom[name] = {}
    for _, id in ids do
        local sound = Instance.new("Sound")
        sound.SoundId, sound.Volume = "rbxassetid://" .. id, if name == "steps" or name == "roof" then 0.42 else 0.5
        sound.Parent = SoundService
        table.insert(custom[name], sound)
    end
end
for _, sound in SoundService:GetChildren() do
    local name = sound:IsA("Sound") and FILES[string.match(string.lower(sound.Name), "^%a+")]
    if name then
        sound.Volume = if name == "steps" or name == "roof" then 0.42 else 0.5
        table.insert(custom[name], sound)
    end
end

local function playCustom(name, pitch)
    local list = custom[name]
    if not list or #list == 0 then
        return false
    end
    -- jamais deux fois le meme de suite
    local sound = table.remove(list, math.random(1, math.max(1, #list - 1)))
    table.insert(list, sound)
    sound.PlaybackSpeed = (pitch or 1) * (0.95 + math.random() * 0.1)
    SoundService:PlayLocalSound(sound)
    return true
end

local function playSound(name, pitch)
    sounds[name].PlaybackSpeed = pitch or 1
    SoundService:PlayLocalSound(sounds[name])
end

-- Tintement de piece : deux notes aigues et courtes, comme sur le site
local function coinSound(pitch)
    if not playCustom("coin", pitch) then
        playSound("coin", 3 * pitch)
        playSound("shine", 5.4 * pitch)
    end
end

-- ===== Deroulement =====

-- La tenue choisie, ou celle qu'on essaie dans la boutique
local tried = {}
local function dress()
    local cape = tried.Cape or state.Cape or ""
    runner:wear(tried.Skin or state.Skin or "ninja", cape)
    runner:setTag(if cape == "cc" then "Content Creator" elseif state.Creator then "Creator" else nil)
end

local function setState(data)
    if data then
        state = data
        hud:setState(state)
        dress()
    end
end

local camHeight, camX = 0, 0

local function begin()
    sim = newSim(modeId)
    sim.started = true
    world:reset(sim)
    camHeight, camX = sim.y, 0
    mode = "run"
    hud:show("run")
    hud:say(if sim.cfg.LAVA then "Le sol, c'est de la lave !" else "Évite les pièces !", 2.5)
    remotes.StartRun:FireServer(modeId)
end

-- Le film : la toute premiere fois qu'on entre dans le jeu, avant le menu
local function startIntro()
    sim = newSim()
    world:reset(sim)
    intro = Intro.new(sim)
    world.intro = intro
    runner.moves.jumps = 3 -- le prochain saut est un salto
    mode = "intro"
    hud.introTitle.Visible = false
    hud:show("intro")
end

local function goMenu()
    sim = newSim()
    world:reset(sim)
    mode = "menu"
    hud:show("menu")
end

local function endIntro()
    if intro then
        intro = nil
        hud.flash.BackgroundTransparency = 0.1
        hud.flash.Visible = true
        remotes.IntroSeen:FireServer()
        goMenu()
    end
end

-- Touche R : nouvelle partie tout de suite, le temps en cours est garde
local play
local function restart()
    if mode == "intro" then
        endIntro()
    elseif mode == "run" or mode == "pause" then
        local time = math.floor(sim.clean * 100)
        task.spawn(function()
            setState(remotes.EndRun:InvokeServer(time))
        end)
        begin()
    else
        play()
    end
end

function play()
    if mode == "run" or mode == "pause" or mode == "intro" then
        return
    end
    begin()
end

local function finish()
    mode = "over"
    hud:showOver(sim)
    local data, isRecord = remotes.EndRun:InvokeServer(math.floor(sim.clean * 100), if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "mobile" else "pc")
    setState(data)
    if data then
        hud:setRecord(isRecord, Config.best(data, modeId))
    end
end

local function pause()
    if mode == "run" and not sim.dead then
        mode = "pause"
        hud:show("pause")
    end
end

local function resume()
    if mode == "pause" then
        mode = "run"
        hud:show("run")
    end
end

-- Menu Creator (F2, ou le bouton du menu), seulement pour le createur (le serveur verifie aussi)
local function closeAdmin()
    if hud.screens.admin.Visible then
        hud:show(if mode == "pause" or mode == "over" then mode else "menu")
    end
end

local function toggleAdmin()
    if hud.screens.admin.Visible then
        closeAdmin()
    elseif state.Creator and mode ~= "intro" and not (mode == "run" and sim.dead) then
        pause()
        hud:openAdmin()
    end
end

local buying = false
hud = Hud.new(player:WaitForChild("PlayerGui"), Config, {
    play = play,
    mode = function(id)
        modeId = id
    end,
    skip = endIntro,
    menu = goMenu,
    pause = pause,
    resume = resume,
    quit = function()
        if mode == "pause" then
            finish()
        end
    end,
    buy = function(id)
        if not buying then
            buying = true
            local before = state.Coins
            setState(remotes.Buy:InvokeServer(id))
            if state.Coins < before then
                playSound("power", 1.3)
            end
            buying = false
        end
    end,
    giftSound = function()
        playSound("power", 1.3)
    end,
    robux = function(id) -- ouvre la fenetre d'achat de Roblox ; la suite arrive par Gifted
        MarketplaceService:PromptGamePassPurchase(player, Config.pass(id))
    end,
    robuxPrice = function(id)
        local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, Config.pass(id), Enum.InfoType.GamePass)
        return ok and info.IsForSale and info.PriceInRobux or nil
    end,
    equip = function(id)
        if not buying then
            buying = true
            tried = {}
            setState(remotes.Equip:InvokeServer(id))
            buying = false
        end
    end,
    try = function(kind, id)
        tried = if kind then { [kind] = id } else {}
        dress()
        if kind == "Cape" then
            runner.human.gust = 1
        end
    end,
    closeAdmin = closeAdmin,
    openAdmin = toggleAdmin,
    admin = function(...)
        local ok, result = pcall(remotes.Admin.InvokeServer, remotes.Admin, ...)
        return ok and result or nil
    end,
    trade = function(...)
        local ok, result = pcall(remotes.Trade.InvokeServer, remotes.Trade, ...)
        return if ok then result else nil
    end,
    leaderboard = function(id)
        local ok, list = pcall(remotes.GetLeaderboard.InvokeServer, remotes.GetLeaderboard, id)
        return ok and list or {}
    end,
})
hud:setState(state)
hud:show("") -- rien avant de savoir s'il faut montrer le film
local loading = true

-- Un cadeau du createur vient d'arriver
remotes.Gifted.OnClientEvent:Connect(function(data, news)
    tried = {}
    setState(data)
    if #news > 0 then
        while loading do
            task.wait(0.1)
        end
        hud:gift(news)
    end
end)

-- Echanges : invitation recue, offre qui change, fin
remotes.TradeNews.OnClientEvent:Connect(function(kind, news)
    if kind == "invite" then
        hud.invite = { Id = news.Id, Name = news.Name, limit = os.clock() + 55 }
        hud:drawInvite()
        if mode ~= "run" then
            coinSound(1)
        end
    elseif kind == "refused" then
        if mode ~= "run" then
            hud:toast(news.Name .. " ne veut pas échanger")
        end
    elseif kind == "trade" then
        if loading or mode == "run" or mode == "pause" or mode == "intro" then -- en pleine course : pas maintenant
            remotes.Trade:InvokeServer("cancel")
        else
            hud:setTrade(news)
        end
    elseif kind == "close" then
        tried = {}
        setState(news.Data)
        if mode ~= "run" then
            if news.Done then
                playSound("power", 1.3)
            end
            hud:closeTrade(news.Text)
        else
            hud.trade = nil
        end
    end
end)

-- ===== Commandes =====
local function command(name)
    if mode ~= "run" then
        return
    end
    if name == "left" then
        sim:move(-1)
    elseif name == "right" then
        sim:move(1)
    elseif name == "jump" then
        sim:jump()
    elseif name == "slide" then
        sim:slide()
    end
end

-- Les touches suivent leur place sur le clavier : WASD = ZQSD sur un AZERTY
local K = Enum.KeyCode
local KEYS = {
    [K.Left] = "left", [K.A] = "left", [K.DPadLeft] = "left",
    [K.Right] = "right", [K.D] = "right", [K.DPadRight] = "right",
    [K.Up] = "jump", [K.W] = "jump", [K.Space] = "jump", [K.DPadUp] = "jump", [K.ButtonA] = "jump",
    [K.Down] = "slide", [K.S] = "slide", [K.DPadDown] = "slide", [K.ButtonB] = "slide",
}

local swipe = nil
local stickReady = true

UserInputService.InputBegan:Connect(function(input, processed)
    if input.UserInputType == Enum.UserInputType.Touch then
        if not processed then
            swipe = { input = input, from = input.Position, start = os.clock() }
        end
        return
    end
    if input.KeyCode == K.F2 and not loading then
        toggleAdmin()
        return
    end
    if processed or loading or hud.screens.admin.Visible or hud.screens.trade.Visible then
        return
    end
    if input.KeyCode == K.R or input.KeyCode == K.ButtonY then
        restart()
        return
    end
    if mode == "intro" then
        if input.KeyCode == K.Space or input.KeyCode == K.Return or input.KeyCode == K.ButtonA then
            endIntro()
        end
        return
    end
    if input.KeyCode == K.P or input.KeyCode == K.ButtonStart then
        if mode == "pause" then
            resume()
        else
            pause()
        end
    elseif (input.KeyCode == K.Return or input.KeyCode == K.ButtonA) and (mode == "over" or hud.screens.menu.Visible) then
        play()
    elseif KEYS[input.KeyCode] then
        command(KEYS[input.KeyCode])
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if swipe and input == swipe.input and not swipe.done then
        local d = input.Position - swipe.from
        if math.max(math.abs(d.X), math.abs(d.Y)) > 28 then
            swipe.done = true
            if math.abs(d.X) > math.abs(d.Y) then
                command(if d.X < 0 then "left" else "right")
            else
                command(if d.Y < 0 then "jump" else "slide")
            end
        end
    elseif input.KeyCode == K.Thumbstick1 then
        local p = input.Position
        if p.Magnitude < 0.4 then
            stickReady = true
        elseif stickReady and p.Magnitude > 0.7 then
            stickReady = false
            if math.abs(p.X) > math.abs(p.Y) then
                command(if p.X < 0 then "left" else "right")
            else
                command(if p.Y > 0 then "jump" else "slide")
            end
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if swipe and input == swipe.input then
        swipe = nil
    end
end)

-- Touches affichees a l'ecran, avec les vraies lettres du clavier (ZQSD ou WASD)
local function lightKeys()
    local lit = {}
    for _, input in UserInputService:GetKeysPressed() do
        local name = KEYS[input.KeyCode]
        if name then
            lit[name] = true
        end
    end
    for name in hud.keys do
        hud:lightKey(name, lit[name] == true)
    end
end
local function showKeys()
    hud.keyboard.Visible = UserInputService.KeyboardEnabled
    for key, name in { [K.W] = "jump", [K.A] = "left", [K.S] = "slide", [K.D] = "right" } do
        local ok, text = pcall(UserInputService.GetStringForKeyCode, UserInputService, key)
        if ok and #text == 1 then
            hud.keys[name].Text = text:upper()
        end
    end
end
showKeys()
UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(showKeys)
UserInputService.InputBegan:Connect(lightKeys)
UserInputService.InputEnded:Connect(lightKeys)
UserInputService.WindowFocusReleased:Connect(lightKeys)
UserInputService.WindowFocusReleased:Connect(pause)
GuiService.MenuOpened:Connect(pause)

-- ===== Evenements de la course =====
local function handle(event)
    local kind, obj = event.kind, event.obj
    if kind == "spawn" then
        world:spawn(obj)
    elseif kind == "remove" then
        world:remove(obj)
    elseif kind == "coin" then
        coinSound(1)
        runner:effect("coin")
    elseif kind == "timerStop" then
    elseif kind == "land" then
        if not playCustom("land") then
            playSound("land", 0.7 + math.random() * 0.06) -- grave et doux
        end
        runner:effect("land")
    elseif kind == "jump" or kind == "roll" then
        if not playCustom(kind) then
            playSound(kind, 0.95 + math.random() * 0.1)
        end
    elseif kind == "lavaBounce" then
        playSound("jump", 0.8)
        runner:effect("lava")
    -- un choc ("bump", "stumble") : juste l'ecran rouge, aucun bruit, c'est voulu
    elseif kind == "crash" then
        -- perdu : silence et aucun texte, c'est voulu
        if sim.deathReason == "lava" then
            runner:effect("lava")
        end
        local crashed = sim
        task.delay(1.1, function()
            if sim == crashed and mode == "run" then
                finish()
            end
        end)
    end
end

-- ===== Camera et boucle principale =====

local function updateCamera(dt)
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    local z = world:toWorld(sim.viewZ)
    local portrait = camera.ViewportSize.Y > camera.ViewportSize.X
    camera.CameraType = Enum.CameraType.Scriptable
    if mode == "menu" then
        camera.FieldOfView = if portrait then 72 else 52
        camHeight, camX = 0, 0
        if hud:trying() then -- le personnage a cote de la fenetre
            local side = if portrait then 0 else -3.05 * camera.ViewportSize.X / camera.ViewportSize.Y
            camera.CFrame = CFrame.lookAt(Vector3.new(side, 3.3, z + (if portrait then 12.8 else 9.9)), Vector3.new(side, if portrait then -1.6 else 2.4, z))
            return
        end
        -- accueil : le coureur a droite de la liste des modes (au milieu sur un telephone droit)
        local angle = math.sin(os.clock() * 0.4) * 0.05
        camera.FieldOfView = if portrait then 63 else 42
        local shift = if portrait then 0 else -3.5 * camera.ViewportSize.X / camera.ViewportSize.Y
        local far = if portrait then 15.8 else 16.5
        camera.CFrame = CFrame.lookAt(Vector3.new(math.sin(angle) * far + shift, if portrait then 7.6 else 4.9, z + far), Vector3.new(shift, if portrait then 3.3 else 3.6, z))
        return
    end
    if intro then
        camera.FieldOfView = intro.fov * (if portrait then 1.34 else 1)
        local base = Vector3.new(0, 0, z)
        camera.CFrame = CFrame.lookAt(base + intro.eye, base + intro.look)
        camHeight, camX = 0, 0
        return
    end
    -- stable : elle glisse doucement, sans se pencher ni trembler
    camHeight += (sim.viewY - camHeight) * (1 - math.exp(-dt * 6))
    camX += (sim.viewX * 0.55 - camX) * (1 - math.exp(-dt * 8))
    camera.FieldOfView = (if portrait then 86 else 64) + 8 * math.min(1.25, (sim.cruise - 45) / 65)
    camera.CFrame = CFrame.lookAt(Vector3.new(camX, camHeight + 10.4, z + 14), Vector3.new(camX, camHeight + 1.5, z - 22))
end

local lastStride = 0
local showYaw = math.pi -- le personnage se tourne pour montrer sa cape
local INTRO_SOUNDS = {
    wave = { "roll", 0.4 }, start = { "roll", 1.2 }, title = { "hit", 0.7 },
}

RunService:BindToRenderStep("CoinRunner", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if mode == "run" then
        sim:step(dt)
    end
    if intro then
        intro:update(math.min(dt, 0.1))
        for _, name in intro.sounds do
            if name == "ting" then
                coinSound(1.1)
            else
                playSound(unpack(INTRO_SOUNDS[name]))
            end
        end
        table.clear(intro.sounds)
        if intro.done then
            endIntro()
        end
    end
    for _, event in sim:drainEvents() do
        handle(event)
    end
    local step = if intro then intro.step else dt -- ralenti du film
    runner.moves.posing = mode == "menu" and not hud:trying()
    world:showLobby(mode == "menu" and not loading)
    world:update(step)
    local sway = math.sin(os.clock() * 0.8)
    local wanted = if hud:trying() == "Cape" then 0.55 + 0.35 * sway elseif hud:trying() then math.pi + 0.5 * sway else math.pi
    showYaw += (wanted - showYaw) * (1 - math.exp(-dt * 5))
    runner.hideTag = hud:trying() ~= nil -- pas d'etiquette dans la boutique
    runner:update(step, sim, world:toWorld(sim.viewZ), if intro and intro.still then "menu" else mode, if intro then intro.yaw elseif mode == "menu" then showYaw else nil)
    local running = (mode == "run" or (intro and not intro.still)) and sim.grounded and not sim.dead and sim.roll <= 0
    if #custom.steps > 0 then -- un son par pas : le pied touche juste avant que les jambes se croisent
        local stride = math.floor((runner.moves.phase + 0.5) / math.pi)
        if running and stride ~= lastStride then
            if not (sim.viewY > 1 and playCustom("roof")) then
                playCustom("steps")
            end
        end
        lastStride = stride
    elseif sounds.steps.Playing ~= (running == true) then
        sounds.steps.Playing = running == true
    end
    sounds.steps.PlaybackSpeed = 1.3 + sim.speed / 75
    updateCamera(dt)
    hud:animate(dt)
    if intro then
        hud:updateIntro(intro)
    else
        hud:updateRun(if mode == "run" then dt else 0, sim)
    end
end)

-- Cache l'interface Roblox inutile ici (peut echouer au tout debut, on reessaie)
task.spawn(function()
    for _ = 1, 10 do
        local ok = pcall(function()
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
            StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
            StarterGui:SetCore("ResetButtonCallback", false)
        end)
        if ok then
            break
        end
        task.wait(1)
    end
end)

-- Le modele Baseplate a un sol inutile
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate then
    baseplate:Destroy()
end

local loaded = pcall(function()
    setState(remotes.GetState:InvokeServer())
end)
progress(0.75)
-- attend que le personnage soit construit (12 secondes au plus)
local limit = os.clock() + 12
while not runner.human.ready and os.clock() < limit do
    task.wait()
end
progress(1)
if loaded and state.Intro == false then
    startIntro()
else
    hud:show("menu")
end
loading = false
