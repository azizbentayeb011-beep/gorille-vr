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
local UserService = game:GetService("UserService")
local MarketplaceService = game:GetService("MarketplaceService")

local Config = require(ReplicatedStorage:WaitForChild("CoinRunner"):WaitForChild("Config"))
local Trade = require(ReplicatedStorage.CoinRunner:WaitForChild("Trade"))

-- Dans Studio, les DataStores peuvent etre desactives : le jeu marche sans sauvegarde.
-- boards : un classement par mode. Valeur rangee : temps x 3 + appareil (voir DEVICES).
local boards = {}
local DEVICES = { mobile = 1, pc = 2 } -- 0 : inconnu
local okStore, store, giftStore = pcall(function()
    for _, mode in Config.MODES do
        boards[mode.Id] = DataStoreService:GetOrderedDataStore("CoinRunnerTop_" .. mode.Id)
    end
    return DataStoreService:GetDataStore("MangoRushSave_v1"), DataStoreService:GetDataStore("CoinRunnerGifts_v1")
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
local trading = remote("RemoteFunction", "Trade") -- echanges entre joueurs
local tradeNews = remote("RemoteEvent", "TradeNews")
local startRun = remote("RemoteEvent", "StartRun")
local introSeen = remote("RemoteEvent", "IntroSeen")

-- ===== Donnees =====
local profiles = {} -- [player] = { data, canSave, dirty, runStart, busy }

local function newData()
    return { Coins = 0, BestTime = 0, Best = {}, Devices = {}, Intro = false, Owned = { ninja = true }, Skin = "ninja", Gifts = {}, Received = { Coins = 0 }, Passes = {} }
end

-- les bonus n'existent plus : ce qui a ete depense pour eux est rendu
local OLD_PRICES = { repel = 250, magnet = 250, slow = 250, double = 250, sneakers = 250, jet = 400 }

local function readSave(saved)
    local data = newData()
    if type(saved) == "table" then
        data.Coins = tonumber(saved.Coins) or data.Coins
        data.BestTime = tonumber(saved.BestTime) or data.BestTime
        data.Coins += math.max(0, (tonumber(saved.Boards) or 0) - 3) * 300 -- anciens skates achetes : rendus en pieces
        for _, mode in Config.MODES do -- records des autres modes
            data.Best[mode.Id] = type(saved.Best) == "table" and tonumber(saved.Best[mode.Id]) or nil
            local device = type(saved.Devices) == "table" and saved.Devices[mode.Id]
            data.Devices[mode.Id] = if DEVICES[device] then device else nil
        end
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
        for id, level in if type(saved.Levels) == "table" then saved.Levels else {} do
            data.Coins += (OLD_PRICES[id] or 0) * (2 ^ math.clamp(tonumber(level) or 0, 0, 5) - 1)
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
-- { Items = { cc = true }, Coins = total donne }
local function readGift(saved)
    local gift = { Items = {}, Coins = 0 }
    if type(saved) == "table" then
        for id, on in if type(saved.Items) == "table" then saved.Items else {} do
            gift.Items[id] = (on == true and Config.item(id) ~= nil) or nil
        end
        gift.Coins = tonumber(saved.Coins) or 0
    end
    return gift
end

-- Verse au joueur ce qu'il n'a pas encore recu ; renvoie la liste des nouveautes (objets, ou nombre de pieces)
local function applyGift(player, profile, gift)
    local data, news = profile.data, {}
    for id in gift.Items do
        if not data.Gifts[id] then
            local item, kind = Config.item(id)
            table.insert(news, id)
            if not data.Creator then
                data[kind] = id -- mis tout de suite
            end
        end
    end
    data.Gifts = table.clone(gift.Items)
    local more = gift.Coins - data.Received.Coins
    if more > 0 then
        data.Coins += more
        data.Received.Coins = gift.Coins
        table.insert(news, more)
    end
    giveCreatorItems(player, data)
    profile.dirty = true
    return news
end

-- Objets achetes en Robux : on redemande a Roblox a chaque arrivee (jamais lu dans la sauvegarde)
local function readPasses(player)
    local passes, left = {}, 0
    for id in Config.PASSES do
        local pass = Config.pass(id)
        if pass then
            left += 1
            task.spawn(function()
                for attempt = 1, 3 do
                    local ok, owned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass)
                    if ok then
                        passes[id] = owned or nil
                        break
                    end
                    task.wait(attempt)
                end
                left -= 1
            end)
        end
    end
    local limit = os.clock() + 8
    while left > 0 and os.clock() < limit do
        task.wait()
    end
    return passes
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
        for _, mode in Config.MODES do
            local value = Config.best(profile.data, mode.Id) * 3 + (DEVICES[profile.data.Devices[mode.Id]] or 0)
            if value >= 3 and profile.ranked[mode.Id] ~= value then
                boards[mode.Id]:SetAsync(tostring(player.UserId), value)
                profile.ranked[mode.Id] = value
            end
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
    local profile = { data = readSave(ok and saved or nil), canSave = ok, dirty = false, ranked = {} }
    profile.data.Passes = readPasses(player)
    if not player.Parent then
        return
    end
    giveCreatorItems(player, profile.data)
    local news = {}
    if okStore and ok then
        local found, gift = pcall(giftStore.GetAsync, giftStore, "u_" .. player.UserId)
        if found then
            news = applyGift(player, profile, readGift(gift))
        end
    end
    profiles[player] = profile
    refreshStats(player, profile)
    if #news > 0 then -- offert pendant son absence : il le voit en arrivant
        gifted:FireClient(player, profile.data, news)
    end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
    task.spawn(onPlayer, player)
end

local leaveTrades -- voir plus bas
Players.PlayerRemoving:Connect(function(player)
    leaveTrades(player)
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

startRun.OnServerEvent:Connect(function(player, mode)
    local profile = profiles[player]
    if profile then
        profile.runStart, profile.mode = os.clock(), Config.mode(mode).Id
    end
end)

introSeen.OnServerEvent:Connect(function(player)
    local profile = profiles[player]
    if profile and not profile.data.Intro then -- le film d'introduction est passe
        profile.data.Intro = true
        profile.dirty = true
    end
end)

local function cleanNumber(value, max)
    if type(value) ~= "number" or value ~= value then
        return 0
    end
    return math.floor(math.clamp(value, 0, max))
end

endRun.OnServerInvoke = function(player, time, device)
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
        if final > Config.best(data, profile.mode) then
            record = true
            data.Devices[profile.mode] = if DEVICES[device] then device else nil
            if profile.mode == "normal" then
                data.BestTime = final
            else
                data.Best[profile.mode] = final
            end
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
    if Config.item(id) then
        local item, kind = Config.item(id)
        if not item.Creator and not item.Gift and not Config.owns(data, id) and data.Coins >= item.Price then
            data.Coins -= item.Price
            data.Owned[id] = true
            data[kind] = id
            profile.dirty = true
        end
    end
    refreshStats(player, profile)
    return data
end

-- Achat en Robux termine : l'objet est a lui, et mis tout de suite
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, pass, bought)
    local profile = profiles[player]
    if not bought or not profile then
        return
    end
    for id in Config.PASSES do
        if Config.pass(id) == pass then
            local _, kind = Config.item(id)
            profile.data.Passes[id] = true
            profile.data[kind] = id
            profile.dirty = true
            gifted:FireClient(player, profile.data, {})
        end
    end
end)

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

-- ===== Echanges =====
local trades = {} -- [joueur] = echange en cours (le meme objet pour les deux)
local invites = {} -- [joueur qui invite] = { to, time }
local INVITE_TIME = 60

-- Ce que voit un joueur : son offre, celle de l'autre, et qui a accepte
local function sendTrade(trade)
    for who, other in trade.other do
        local has = {}
        for _, list in { Config.CAPES, Config.SKINS } do
            for _, item in list do
                has[item.Id] = Config.owns(profiles[other].data, item.Id) or nil
            end
        end
        tradeNews:FireClient(who, "trade", {
            Name = other.Name, Version = trade.version, Has = has,
            Mine = trade.offers[who], Theirs = trade.offers[other],
            ReadyMine = trade.ready[who] == true, ReadyTheirs = trade.ready[other] == true,
        })
    end
end

-- by : celui qui annule (il le sait deja)
local function closeTrade(trade, text, done, by)
    for who in trade.other do
        trades[who] = nil
    end
    for who in trade.other do
        if profiles[who] then
            tradeNews:FireClient(who, "close", { Text = if who == by then nil else text, Done = done == true, Data = profiles[who].data })
        end
    end
end

function leaveTrades(player)
    invites[player] = nil
    for from, invite in table.clone(invites) do
        if invite.to == player then
            invites[from] = nil
        end
    end
    if trades[player] then
        closeTrade(trades[player], player.Name .. " est parti : échange annulé")
    end
end

local function invited(from, to)
    local invite = invites[from]
    return invite ~= nil and invite.to == to and not invite.refused and os.clock() - invite.time < INVITE_TIME
end

local function startTrade(a, b)
    invites[a], invites[b] = nil, nil
    local trade = Trade.new(a, b)
    trades[a], trades[b] = trade, trade
    sendTrade(trade)
end

-- Sans sauvegarde chargee, un objet donne reviendrait a la prochaine visite : pas d'echange
local function canTrade(player)
    return profiles[player] ~= nil and (profiles[player].canSave or not okStore)
end

local function playerById(id)
    return if type(id) == "number" and id == math.floor(id) then Players:GetPlayerByUserId(id) else nil
end

local tradeActions = {
    -- Les autres joueurs de la partie
    list = function(player)
        local list = {}
        for _, other in Players:GetPlayers() do
            if other ~= player and canTrade(other) then
                table.insert(list, { Id = other.UserId, Name = other.Name, Busy = trades[other] ~= nil, Asked = invited(player, other), Asks = invited(other, player) })
            end
        end
        return list
    end,
    invite = function(player, id)
        local other = playerById(id)
        if not other or other == player or not canTrade(other) then
            return "Ce joueur n'est plus là"
        elseif not canTrade(player) then
            return "Échanges indisponibles pour l'instant"
        elseif trades[player] or trades[other] then
            return other.Name .. " est déjà en échange"
        elseif invited(other, player) then -- il m'a deja invite : on commence
            startTrade(player, other)
            return nil
        end
        local last = invites[player]
        if last and os.clock() - last.time < (if last.to == other then 15 else 3) then
            return "Attends un peu avant de réinviter"
        end
        invites[player] = { to = other, time = os.clock() }
        tradeNews:FireClient(other, "invite", { Id = player.UserId, Name = player.Name })
        return "Invitation envoyée à " .. other.Name
    end,
    answer = function(player, id, yes)
        local other = playerById(id)
        if not other or not invited(other, player) then
            return "Cette invitation est finie"
        elseif yes ~= true then
            invites[other].refused = true -- la demande compte encore pour l'attente
            tradeNews:FireClient(other, "refused", { Name = player.Name })
            return nil
        elseif trades[player] or trades[other] or not canTrade(player) or not canTrade(other) then
            return other.Name .. " est déjà en échange"
        end
        startTrade(player, other)
        return nil
    end,
    offer = function(player, items, coins)
        local trade = trades[player]
        if trade then
            Trade.offer(Config, trade, player, items, coins, profiles[player].data, profiles[trade.other[player]].data)
            sendTrade(trade)
        end
        return nil
    end,
    accept = function(player, yes, version)
        local trade = trades[player]
        if not trade then
            return nil
        end
        local agreed, round = Trade.accept(trade, player, yes, version), (trade.round or 0) + 1
        trade.round = round
        sendTrade(trade)
        if agreed then -- encore 3 secondes pour changer d'avis
            task.delay(Trade.COUNTDOWN, function()
                if trades[player] ~= trade or trade.round ~= round or not Trade.agreed(trade) then
                    return
                end
                local datas, people = {}, {}
                for who in trade.other do
                    datas[who] = profiles[who].data
                    table.insert(people, who)
                end
                local done = Trade.finish(Config, trade, datas)
                closeTrade(trade, if done then "Échange réussi !" else "Échange annulé : une offre n'est plus possible", done)
                for _, who in if done then people else {} do
                    profiles[who].dirty = true
                    refreshStats(who, profiles[who])
                    task.spawn(save, who, profiles[who]) -- tout de suite, pour les deux
                end
            end)
        end
        return nil
    end,
    cancel = function(player)
        if trades[player] then
            closeTrade(trades[player], player.Name .. " a annulé l'échange", false, player)
        end
        return nil
    end,
}

trading.OnServerInvoke = function(player, action, ...)
    local run = type(action) == "string" and tradeActions[action]
    if run and profiles[player] then
        return run(player, ...)
    end
    return nil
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
    -- Offre ou reprend une cape ou un skin ; "Coins" ajoute des pieces
    give = function(_, userId, what, value)
        local item = Config.item(what)
        if not (item and not item.Creator) and what ~= "Coins" then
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

-- Classement d'un mode : les 100 meilleurs, relus au plus une fois par minute
local tops, names = {}, {}

local function findNames(ids)
    local missing = {}
    for _, id in ids do
        if not names[id] then
            table.insert(missing, id)
        end
    end
    if #missing == 0 then
        return
    end
    local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, missing)
    for _, info in if ok then infos else {} do
        names[info.Id] = info.Username
    end
end

getBoard.OnServerInvoke = function(_, id)
    local ranking = type(id) == "string" and boards[id]
    if not ranking then
        return {}
    end
    local top = tops[id] or { list = {}, time = -math.huge }
    tops[id] = top
    if os.clock() - top.time > 60 then
        top.time = os.clock()
        local ok, err = pcall(function()
            local list, ids = {}, {}
            for _, entry in ranking:GetSortedAsync(false, 100):GetCurrentPage() do
                local userId = tonumber(entry.key)
                table.insert(ids, userId)
                table.insert(list, {
                    Id = userId, Score = entry.value // 3, Device = ({ "mobile", "pc" })[entry.value % 3],
                    Creator = game.CreatorType == Enum.CreatorType.User and userId == game.CreatorId,
                })
            end
            findNames(ids)
            for _, entry in list do
                entry.Name = names[entry.Id] or "Joueur"
            end
            top.list = list
        end)
        if not ok then
            warn("[CoinRunner] Classement indisponible : " .. tostring(err))
        end
    end
    return top.list
end

remotes.Parent = ReplicatedStorage
