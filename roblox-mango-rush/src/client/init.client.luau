--[[
    MANGO RUSH - client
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

local shared = ReplicatedStorage:WaitForChild("MangoRush")
local Config = require(shared:WaitForChild("Config"))
local Sim = require(shared:WaitForChild("Sim"))
local World = require(script:WaitForChild("World"))
local Runner = require(script:WaitForChild("Runner"))
local Hud = require(script:WaitForChild("Hud"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("MangoRemotes")

local mode = "menu" -- "menu", "run", "pause", "over"
local state = { Coins = 0, Best = 0, Boards = 0, Levels = { magnet = 0, sneakers = 0, double = 0, jet = 0 } }
local hud

local function newSim()
    local rng = Random.new()
    local durations = {}
    for _, power in Config.POWERS do
        durations[power.Id] = Config.duration(power, state.Levels[power.Id])
    end
    return Sim.new(Config, {
        rng = function()
            return rng:NextNumber() * 0.999999 -- toujours < 1
        end,
        durations = durations,
        boards = state.Boards,
    })
end

local sim = newSim()
local world = World.new(Config, sim, UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
local runner = Runner.new(world.folder)

-- ===== Sons (fournis avec Roblox) =====
local sounds = {}
for name, info in {
    coin = { "rbxasset://sounds/electronicpingshort.wav", 0.25 },
    jump = { "rbxasset://sounds/action_jump.mp3", 0.5 },
    roll = { "rbxasset://sounds/swoosh.wav", 0.4 },
    power = { "rbxasset://sounds/electronicpingshort.wav", 0.6 },
    hit = { "rbxasset://sounds/collide.wav", 0.8 },
} do
    local sound = Instance.new("Sound")
    sound.SoundId, sound.Volume = info[1], info[2]
    sound.Parent = SoundService
    sounds[name] = sound
end
local coinStreak, lastCoin = 0, 0

local function playSound(name, pitch)
    sounds[name].PlaybackSpeed = pitch or 1
    SoundService:PlayLocalSound(sounds[name])
end

-- ===== Deroulement =====
local shake = 0

local function setState(data)
    if data then
        state = data
        hud:setState(state)
    end
end

local function play()
    if mode == "run" or mode == "pause" then
        return
    end
    sim = newSim()
    sim.started = true
    world:reset(sim)
    mode = "run"
    hud:show("run")
    hud:say("C'est parti !")
    remotes.StartRun:FireServer()
end

local function finish()
    mode = "over"
    hud:showOver(sim)
    local data, isRecord = remotes.EndRun:InvokeServer(math.floor(sim.score), sim.coins)
    setState(data)
    if data then
        hud:setRecord(isRecord, data.Best)
    end
end

local function goMenu()
    sim = newSim()
    world:reset(sim)
    mode = "menu"
    hud:show("menu")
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

local function useBoard()
    if mode == "run" and sim:useBoard() then
        state.Boards -= 1
        remotes.UseBoard:FireServer()
    end
end

local buying = false
hud = Hud.new(player:WaitForChild("PlayerGui"), Config, {
    play = play,
    menu = goMenu,
    pause = pause,
    resume = resume,
    board = useBoard,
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
    leaderboard = function()
        return remotes.GetLeaderboard:InvokeServer() or {}
    end,
})
hud:setState(state)
hud:show("menu")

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
    elseif name == "board" then
        useBoard()
    end
end

-- Les touches suivent leur place sur le clavier : WASD = ZQSD sur un AZERTY
local K = Enum.KeyCode
local KEYS = {
    [K.Left] = "left", [K.A] = "left", [K.DPadLeft] = "left",
    [K.Right] = "right", [K.D] = "right", [K.DPadRight] = "right",
    [K.Up] = "jump", [K.W] = "jump", [K.Space] = "jump", [K.DPadUp] = "jump", [K.ButtonA] = "jump",
    [K.Down] = "slide", [K.S] = "slide", [K.DPadDown] = "slide", [K.ButtonB] = "slide",
    [K.E] = "board", [K.ButtonX] = "board",
}

local swipe, lastTap = nil, 0
local stickReady = true

UserInputService.InputBegan:Connect(function(input, processed)
    if input.UserInputType == Enum.UserInputType.Touch then
        if not processed then
            swipe = { input = input, from = input.Position, start = os.clock() }
        end
        return
    end
    if processed then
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
        -- double tape = skate
        if not swipe.done and os.clock() - swipe.start < 0.25 then
            if os.clock() - lastTap < 0.35 then
                command("board")
                lastTap = 0
            else
                lastTap = os.clock()
            end
        end
        swipe = nil
    end
end)

UserInputService.WindowFocusReleased:Connect(pause)
GuiService.MenuOpened:Connect(pause)

-- ===== Evenements de la course =====
local POWER_NAMES = {}
for _, power in Config.POWERS do
    POWER_NAMES[power.Id] = power.Icon .. " " .. power.Name .. " !"
end

local function handle(event)
    local kind, obj = event.kind, event.obj
    if kind == "spawn" then
        world:spawn(obj)
    elseif kind == "remove" then
        world:remove(obj)
    elseif kind == "coin" then
        local now = os.clock()
        coinStreak = if now - lastCoin < 0.5 then math.min(coinStreak + 1, 12) else 0
        lastCoin = now
        playSound("coin", 1 + coinStreak * 0.05)
        runner:effect("coin")
    elseif kind == "land" then
        runner:effect("land")
    elseif kind == "power" then
        playSound("power", 0.7)
        hud:say(POWER_NAMES[obj.power])
    elseif kind == "jump" or kind == "roll" then
        playSound(kind)
    elseif kind == "board" then
        playSound("power", 1.3)
        hud:say("🛹 Skate !")
    elseif kind == "boardBreak" then
        playSound("hit", 1.2)
        shake = 1
        hud:say("Sauvé par le skate !")
    elseif kind == "stumble" then
        playSound("hit", 1.5)
        shake = 0.7
        hud:say("Attention, il arrive !")
    elseif kind == "crash" then
        playSound("hit", 0.8)
        shake = 1.5
        local crashed = sim
        task.delay(1.1, function()
            if sim == crashed and mode == "run" then
                finish()
            end
        end)
    end
end

-- ===== Camera et boucle principale =====
local camHeight, camX, camRoll = 0, 0, 0

local function updateCamera(dt)
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    local z = world:toWorld(sim.z)
    local portrait = camera.ViewportSize.Y > camera.ViewportSize.X
    camera.CameraType = Enum.CameraType.Scriptable
    if mode == "menu" then
        camera.FieldOfView = if portrait then 70 else 50
        camHeight, camX = 0, 0
        local angle = math.sin(os.clock() * 0.4) * 0.35
        local eye = Vector3.new(math.sin(angle) * 14, 4.2, z + math.cos(angle) * 14)
        camera.CFrame = CFrame.lookAt(eye, Vector3.new(0, 2, z))
        return
    end
    camHeight += (sim.y - camHeight) * math.min(1, dt * 7)
    camX += (sim.x * 0.75 - camX) * math.min(1, dt * 14)
    shake = math.max(0, shake - dt * 3)
    local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * shake
    camera.FieldOfView = (if portrait then 86 else 64) + 8 * (sim.speed - Config.START_SPEED) / (Config.MAX_SPEED - Config.START_SPEED)
    local eye = Vector3.new(camX, camHeight + 9.2, z + 13.5) + jitter
    -- la camera penche dans les virages
    camRoll += ((sim.lane * Config.LANE_WIDTH - sim.x) * -0.009 - camRoll) * math.min(1, dt * 8)
    camera.CFrame = CFrame.lookAt(eye, Vector3.new(camX, camHeight + 3, z - 22)) * CFrame.Angles(0, 0, camRoll)
end

RunService:BindToRenderStep("MangoRush", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if mode == "run" then
        sim:step(dt)
    end
    for _, event in sim:drainEvents() do
        handle(event)
    end
    world:update(dt, mode == "pause")
    runner:update(dt, sim, world:toWorld(sim.z), mode)
    updateCamera(dt)
    hud:updateRun(if mode == "run" then dt else 0, sim)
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

setState(remotes.GetState:InvokeServer())
