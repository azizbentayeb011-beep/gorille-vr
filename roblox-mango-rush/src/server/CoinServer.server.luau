--[[
    COIN RUNNER - serveur
    La course se joue sur l'appareil du joueur ; le serveur garde les pieces,
    la boutique, les records et la sauvegarde, et refuse les temps impossibles.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")

local Config = require(ReplicatedStorage:WaitForChild("CoinRunner"):WaitForChild("Config"))

-- Dans Studio, les DataStores peuvent etre desactives : le jeu marche sans sauvegarde.
local okStore, store, board, giftStore = pcall(function()
    return DataStoreService:GetDataStore("MangoRushSave_v1"), DataStoreService:GetOrderedDataStore("MangoRushTime_v1"), DataStoreService:GetDataStore("CoinRunnerGifts_v1")
end)
if not okStore then
    warn("[CoinRunner] Sauvegarde indisponible (jeu non publie ?)")
end

-- ===== Reseau =====
local remotes = Instance.new("Folder")
remotes.Name = "CoinRemotes"

local function remote(class, name)
    local r = Instance.new(class)
    r.Name = name
    r.Parent = remotes
    return r
end

local getState = remote("RemoteFunction", "GetState")
local buy = remote("RemoteFunction", "Buy")
local equip = remote("RemoteFunction", "Equip")
local endRun = remote("RemoteFunction", "EndRun")
local getBoard = remote("RemoteFunction", "GetLeaderboard")
local admin = remote("RemoteFunction", "Admin") -- menu F2, createur seulement
local gifted = remote("RemoteEvent", "Gifted")
local startRun = remote("RemoteEvent", "StartRun")
local useBoard = remote("RemoteEvent", "UseBoard")
local introSeen = remote("RemoteEvent", "IntroSeen")

-- ===== Donnees =====
local profiles = {} -- [player] = { data, canSave, dirty, runStart, busy }

local function newData()
    local levels = {}
    for _, power in Config.POWERS do
        levels[power.Id] = 0
    end
    return { Coins = 0, BestTime = 0, Boards = Config.START_BOARDS, Levels = levels, Intro = false, Owned = { ninja = true }, Skin = "ninja", Gifts = {}, Received = { Coins = 0, Boards = 0 } }
end

-- anciens noms des bonus dans les sauvegardes
local OLD_IDS = { repel = "magnet", slow = "double", sneakers = "sneakers", jet = "jet" }

local function readSave(saved)
    local data = newData()
    if type(saved) == "table" then
        data.Coins = tonumber(saved.Coins) or data.Coins
        data.BestTime = tonumber(saved.BestTime) or data.BestTime
        data.Boards = tonumber(saved.Boards) or data.Boards
        data.Intro = saved.Intro == true
        for id, owned in if type(saved.Owned) == "table" then saved.Owned else {} do
            local item = Config.item(id)
            if owned == true and item and not item.Creator and not item.Gift then
                data.Owned[id] = true
            end
        end
        for id, on in if type(saved.Gifts) == "table" then saved.Gifts else {} do
            data.Gifts[id] = on == true or nil
        end
        for name in data.Received do -- part des cadeaux deja versee
            data.Received[name] = type(saved.Received) == "table" and tonumber(saved.Received[name]) or 0
        end
        for _, kind in { "Cape", "Skin" } do
            local _, found = Config.item(saved[kind])
            if found == kind or (kind == "Cape" and saved.Cape == "") then
                data[kind] = saved[kind]
            end
        end
        for id in data.Levels do
            local levels = saved.Levels or {}
            data.Levels[id] = math.clamp(tonumber(levels[id] or levels[OLD_IDS[id]]) or 0, 0, Config.MAX_LEVEL)
        end
    end
    return data
end

-- Le createur du jeu : le compte Roblox qui a publie le jeu (ou le chef du groupe).
-- Dans Studio, avant la publication, c'est toi.
local function isCreator(player)
    if game.CreatorId == 0 then
        return RunService:IsStudio()
    elseif game.CreatorType == Enum.CreatorType.Group then
        local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
        return ok and rank == 255
    end
    return player.UserId == game.CreatorId
end

-- La cape speciale n'est qu'a lui ; elle est mise d'office la premiere fois
local function giveCreatorItems(player, data)
    data.Creator = isCreator(player)
    if data.Creator then
        data.Owned.createur = true
        data.Owned.cc = true -- pour la voir avant de l'offrir
        data.Cape = data.Cape or "createur"
    elseif data.Cape == "createur" then
        data.Cape = ""
    end
    if data.Cape ~= "" and not Config.owns(data, data.Cape) then
        data.Cape = ""
    end
    if not Config.owns(data, data.Skin) then
        data.Skin = "ninja"
    end
end

-- Cadeaux du createur, gardes a part pour pouvoir les donner a quelqu'un qui n'est pas connecte :
-- { Items = { cc = true }, Coins = total donne, Boards = total donne }
local function readGift(saved)
    local gift = { Items = {}, Coins = 0, Boards = 0 }
    if type(saved) == "table" then
        for id, on in if type(saved.Items) == "table" then saved.Items else {} do
            gift.Items[id] = (on == true and Config.item(id) ~= nil) or nil
        end
        gift.Coins, gift.Boards = tonumber(saved.Coins) or 0, tonumber(saved.Boards) or 0
    end
    return gift
end

-- Verse au joueur ce qu'il n'a pas encore recu ; renvoie la liste des nouveautes
local function applyGift(player, profile, gift)
    local data, news = profile.data, {}
    for id in gift.Items do
        if not data.Gifts[id] then
            local item, kind = Config.item(id)
            table.insert(news, item.Name)
            if not data.Creator then
                data[kind] = id -- mis tout de suite
            end
        end
    end
    data.Gifts = table.clone(gift.Items)
    for name, word in { Coins = "pièces", Boards = "skates" } do
        local more = gift[name] - data.Received[name]
        if more > 0 then
            data[name] += more
            data.Received[name] = gift[name]
            table.insert(news, "+" .. more .. " " .. word)
        end
    end
    giveCreatorItems(player, data)
    profile.dirty = true
    return news
end

local saving = 0 -- sauvegardes en cours

local function save(player, profile)
    if not profile.canSave or not profile.dirty then
        return
    end
    profile.dirty = false
    saving += 1
    local ok, err = pcall(function()
        store:SetAsync("p_" .. player.UserId, profile.data)
        if profile.data.BestTime > 0 then
            board:SetAsync(tostring(player.UserId), profile.data.BestTime)
        end
    end)
    saving -= 1
    if not ok then
        profile.dirty = true
        warn("[CoinRunner] Sauvegarde ratee : " .. tostring(err))
    end
end

local function refreshStats(player, profile)
    local stats = player:FindFirstChild("leaderstats")
    if stats then
        stats.Record.Value = Config.formatTime(profile.data.BestTime)
        stats["Pièces"].Value = profile.data.Coins
    end
end

-- Attend que les donnees soient chargees
local function getProfile(player)
    local limit = os.clock() + 20
    while not profiles[player] and player.Parent and os.clock() < limit do
        task.wait(0.1)
    end
    return profiles[player]
end

-- ===== Le vrai personnage attend dans un coin =====
-- (le coureur a l'ecran est une copie, geree par le client)
local waitingRoom = Instance.new("SpawnLocation")
waitingRoom.Name = "SalleAttente"
waitingRoom.Anchored = true
waitingRoom.Neutral = true
waitingRoom.Size = Vector3.new(40, 1, 40)
waitingRoom.Position = Vector3.new(0, 300, 1500)
waitingRoom.Transparency = 1
waitingRoom.Parent = workspace

local function parkCharacter(character)
    local root = character:WaitForChild("HumanoidRootPart", 10)
    if root then
        task.wait(0.2)
        character:PivotTo(waitingRoom.CFrame + Vector3.new(0, 5, 0))
        root.Anchored = true
    end
end

local function onPlayer(player)
    player.DevTouchMovementMode = Enum.DevTouchMovementMode.Scriptable
    player.DevComputerMovementMode = Enum.DevComputerMovementMode.Scriptable
    player.CharacterAdded:Connect(parkCharacter)
    if player.Character then
        task.spawn(parkCharacter, player.Character)
    end

    local stats = Instance.new("Folder")
    stats.Name = "leaderstats"
    for name, class in { Record = "StringValue", ["Pièces"] = "IntValue" } do
        local value = Instance.new(class)
        value.Name = name
        value.Parent = stats
    end
    stats.Parent = player

    local ok, saved = false, nil
    if okStore then
        for attempt = 1, 3 do
            ok, saved = pcall(store.GetAsync, store, "p_" .. player.UserId)
            if ok then
                break
            end
            task.wait(attempt)
        end
    end
    if not player.Parent then
        return
    end
    -- si le chargement a echoue, on n'ecrase surtout pas l'ancienne sauvegarde
    local profile = { data = readSave(ok and saved or nil), canSave = ok, dirty = false }
    giveCreatorItems(player, profile.data)
    if okStore and ok then
        local found, gift = pcall(giftStore.GetAsync, giftStore, "u_" .. player.UserId)
        if found then
            applyGift(player, profile, readGift(gift))
        end
    end
    profiles[player] = profile
    refreshStats(player, profile)
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
    task.spawn(onPlayer, player)
end

Players.PlayerRemoving:Connect(function(player)
    local profile = profiles[player]
    profiles[player] = nil
    if profile then
        save(player, profile)
    end
end)

game:BindToClose(function()
    for player, profile in profiles do
        task.spawn(save, player, profile)
    end
    local limit = os.clock() + 20
    while saving > 0 and os.clock() < limit do
        task.wait(0.1)
    end
end)

task.spawn(function()
    while true do
        task.wait(90)
        for player, profile in table.clone(profiles) do
            save(player, profile)
        end
    end
end)

-- ===== Demandes des joueurs =====
getState.OnServerInvoke = function(player)
    local profile = getProfile(player)
    return profile and profile.data
end

startRun.OnServerEvent:Connect(function(player)
    local profile = profiles[player]
    if profile then
        profile.runStart = os.clock()
    end
end)

introSeen.OnServerEvent:Connect(function(player)
    local profile = profiles[player]
    if profile and not profile.data.Intro then -- le film d'introduction est passe
        profile.data.Intro = true
        profile.dirty = true
    end
end)

useBoard.OnServerEvent:Connect(function(player)
    local profile = profiles[player]
    if profile and profile.runStart and profile.data.Boards > 0 then
        profile.data.Boards -= 1
        profile.dirty = true
    end
end)

local function cleanNumber(value, max)
    if type(value) ~= "number" or value ~= value then
        return 0
    end
    return math.floor(math.clamp(value, 0, max))
end

endRun.OnServerInvoke = function(player, time)
    local profile = profiles[player]
    if not profile then
        return nil
    end
    local record = false
    if profile.runStart then
        -- time en centiemes ; on ne peut pas tenir plus longtemps que le temps ecoule
        local elapsed = os.clock() - profile.runStart + 2
        profile.runStart = nil
        local data = profile.data
        local final = cleanNumber(time, elapsed * 100)
        data.Coins += final * Config.COINS_PER_SECOND // 100
        if final > data.BestTime then
            data.BestTime = final
            record = true
        end
        profile.dirty = true
        refreshStats(player, profile)
        if record then
            task.spawn(save, player, profile) -- pour le classement
        end
    end
    return profile.data, record
end

buy.OnServerInvoke = function(player, id)
    local profile = profiles[player]
    if not profile then
        return nil
    end
    local data = profile.data
    local price
    if id == "board" then
        price = Config.BOARD_PRICE
        if data.Coins >= price then
            data.Coins -= price
            data.Boards += 1
            profile.dirty = true
        end
    elseif Config.item(id) then
        local item, kind = Config.item(id)
        if not item.Creator and not item.Gift and not Config.owns(data, id) and data.Coins >= item.Price then
            data.Coins -= item.Price
            data.Owned[id] = true
            data[kind] = id
            profile.dirty = true
        end
    else
        for _, power in Config.POWERS do
            if power.Id == id and data.Levels[id] < Config.MAX_LEVEL then
                price = Config.upgradePrice(power, data.Levels[id])
                if data.Coins >= price then
                    data.Coins -= price
                    data.Levels[id] += 1
                    profile.dirty = true
                end
            end
        end
    end
    refreshStats(player, profile)
    return data
end

-- Met un accessoire deja achete ; remettre la meme cape l'enleve
equip.OnServerInvoke = function(player, id)
    local profile = profiles[player]
    if not profile then
        return nil
    end
    local data = profile.data
    local item, kind = Config.item(id)
    if item and Config.owns(data, id) then
        data[kind] = if kind == "Cape" and data.Cape == id then "" else id
        profile.dirty = true
    end
    return data
end

-- ===== Menu du createur (F2) =====
local function deliver(player, gift)
    local profile = profiles[player]
    if profile then
        local news = applyGift(player, profile, gift)
        refreshStats(player, profile)
        gifted:FireClient(player, profile.data, news)
    end
end

-- Previent les autres serveurs du jeu : le joueur y est peut-etre
task.spawn(pcall, function()
    MessagingService:SubscribeAsync("CoinRunnerGifts", function(message)
        local player = Players:GetPlayerByUserId(tonumber(message.Data) or 0)
        if player and profiles[player] then
            local ok, gift = pcall(giftStore.GetAsync, giftStore, "u_" .. player.UserId)
            if ok then
                deliver(player, readGift(gift))
            end
        end
    end)
end)

local session = {} -- cadeaux sans sauvegarde (Studio)
local function changeGift(userId, edit)
    if not okStore then
        session[userId] = session[userId] or readGift(nil)
        edit(session[userId])
        return true, session[userId]
    end
    local result
    local ok, err = pcall(giftStore.UpdateAsync, giftStore, "u_" .. userId, function(old)
        result = readGift(old)
        edit(result)
        return result
    end)
    if not ok then
        warn("[CoinRunner] Cadeau rate : " .. tostring(err))
    end
    return ok, result
end

local adminActions = {
    -- Cherche un pseudo : les joueurs de ce serveur, sinon tout Roblox (pseudo exact)
    find = function(text)
        text = if type(text) == "string" then text:sub(1, 30):gsub("[%s@]", "") else ""
        local list = {}
        for _, other in Players:GetPlayers() do
            if text == "" or other.Name:lower():find(text:lower(), 1, true) or other.DisplayName:lower():find(text:lower(), 1, true) then
                table.insert(list, { Id = other.UserId, Name = other.Name })
            end
        end
        if #list == 0 and #text >= 3 then
            local ok, id = pcall(Players.GetUserIdFromNameAsync, Players, text)
            if ok and id then
                table.insert(list, { Id = id, Name = text })
            end
        end
        return list
    end,
    -- Ce qu'on a deja offert a ce joueur
    read = function(_, userId)
        if not okStore then
            return session[userId] or readGift(nil)
        end
        local ok, gift = pcall(giftStore.GetAsync, giftStore, "u_" .. userId)
        return ok and readGift(gift) or nil
    end,
    -- Offre ou reprend une cape ou un skin ; "Coins" et "Boards" ajoutent une quantite
    give = function(_, userId, what, value)
        local item = Config.item(what)
        if not (item and not item.Creator) and what ~= "Coins" and what ~= "Boards" then
            return nil
        end
        local ok, gift = changeGift(userId, function(gift)
            if item then
                gift.Items[what] = value == true or nil
            elseif type(value) == "number" and value == value then
                gift[what] += math.floor(math.clamp(value, 0, 100000))
            end
        end)
        if not ok then
            return nil
        end
        local target = Players:GetPlayerByUserId(userId)
        if target and profiles[target] then
            deliver(target, gift)
        else
            task.spawn(pcall, MessagingService.PublishAsync, MessagingService, "CoinRunnerGifts", userId)
        end
        return gift
    end,
}

admin.OnServerInvoke = function(player, action, text, userId, ...)
    local run = type(action) == "string" and adminActions[action]
    -- le serveur verifie a chaque fois : un tricheur ne peut pas s'en servir
    if not run or not profiles[player] or not isCreator(player) then
        return nil
    end
    if action ~= "find" and (type(userId) ~= "number" or userId ~= math.floor(userId)) then
        return nil
    end
    return run(text, userId, ...)
end

-- Classement mondial, relu au plus une fois par minute
local cache, cacheTime, names = {}, -math.huge, {}
getBoard.OnServerInvoke = function()
    if okStore and os.clock() - cacheTime > 60 then
        cacheTime = os.clock()
        local ok, err = pcall(function()
            local list = {}
            for _, entry in board:GetSortedAsync(false, 10):GetCurrentPage() do
                if not names[entry.key] then
                    local found, name = pcall(Players.GetNameFromUserIdAsync, Players, tonumber(entry.key))
                    names[entry.key] = found and name or nil
                end
                table.insert(list, { Name = names[entry.key] or "???", Score = entry.value, Creator = game.CreatorType == Enum.CreatorType.User and tonumber(entry.key) == game.CreatorId })
            end
            cache = list
        end)
        if not ok then
            warn("[CoinRunner] Classement indisponible : " .. tostring(err))
        end
    end
    return cache
end

remotes.Parent = ReplicatedStorage
