--[[
    BRAINROT CLICKER - cote serveur
    A mettre dans : ServerScriptService  (type : Script)
    Il gere les pieces, la boutique, les rebirth et la sauvegarde.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local store = DataStoreService:GetDataStore("BrainrotSave_v1")

-- La boutique. Prix = cout du 1er exemplaire. Income = pieces/seconde par exemplaire.
-- Le cout monte de 15% a chaque exemplaire deja possede.
local SHOP = {
    { Id = "patapouf",  Name = "Patapouf",       Price = 50,       Income = 1 },
    { Id = "nouilleur", Name = "Nouilleur",      Price = 250,      Income = 5 },
    { Id = "banane",    Name = "Banane Turbo",   Price = 1000,     Income = 18 },
    { Id = "croco",     Name = "Croco Fusee",    Price = 5000,     Income = 80 },
    { Id = "cappu",     Name = "Cappuccino Fou", Price = 25000,    Income = 350 },
    { Id = "requin",    Name = "Requin Basket",  Price = 120000,   Income = 1500 },
    { Id = "ananas",    Name = "Ananas Ninja",   Price = 600000,   Income = 7000 },
    { Id = "gnome",     Name = "Gnome Boom",     Price = 3000000,  Income = 32000 },
    { Id = "licorne",   Name = "Licorne Diesel", Price = 15000000, Income = 150000 },
    { Id = "fromage",   Name = "Boss Fromage",   Price = 80000000, Income = 800000 },
}

-- ===== Reseau (RemoteEvents / RemoteFunctions) =====
local folder = Instance.new("Folder")
folder.Name = "Brainrot"
folder.Parent = ReplicatedStorage

local function makeRemote(class, name)
    local r = Instance.new(class)
    r.Name = name
    r.Parent = folder
    return r
end

local clickEvent   = makeRemote("RemoteEvent", "Click")
local buyEvent     = makeRemote("RemoteEvent", "Buy")
local rebirthEvent = makeRemote("RemoteEvent", "Rebirth")
local updateEvent  = makeRemote("RemoteEvent", "Update")
local getShop      = makeRemote("RemoteFunction", "GetShop")
local getState     = makeRemote("RemoteFunction", "GetState")

getShop.OnServerInvoke = function()
    return SHOP
end

-- ===== Donnees des joueurs (en memoire) =====
local data = {} -- data[player] = { Coins, Owned = {id = nombre}, Rebirths }

local function multiplier(d)
    return 1 + 0.25 * d.Rebirths
end

local function perSec(d)
    local total = 0
    for _, item in ipairs(SHOP) do
        total += (d.Owned[item.Id] or 0) * item.Income
    end
    return total * multiplier(d)
end

local function clickValue(d)
    return math.max(1, math.floor(1 * multiplier(d)))
end

local function costOf(item, owned)
    return math.floor(item.Price * (1.15 ^ owned))
end

local function rebirthCost(d)
    return math.floor(1000000 * (d.Rebirths + 1) ^ 2)
end

local function countOwned(d)
    local n = 0
    for _, c in pairs(d.Owned) do
        n += c
    end
    return n
end

local function snapshot(d)
    return {
        Coins = d.Coins,
        PerSec = perSec(d),
        Owned = d.Owned,
        Rebirths = d.Rebirths,
        RebirthCost = rebirthCost(d),
        ClickValue = clickValue(d),
    }
end

local function setStats(player, d)
    local stats = player:FindFirstChild("leaderstats")
    if not stats then return end
    stats.Brainrots.Value = math.clamp(countOwned(d), 0, 2000000000)
    stats.Rebirths.Value = d.Rebirths
end

local function sendUpdate(player)
    local d = data[player]
    if d then
        updateEvent:FireClient(player, snapshot(d))
    end
end

getState.OnServerInvoke = function(player)
    local d = data[player] or { Coins = 0, Owned = {}, Rebirths = 0 }
    return snapshot(d)
end

-- ===== Connexion / deconnexion =====
Players.PlayerAdded:Connect(function(player)
    -- valeurs par defaut tout de suite, pour que le client ait toujours quelque chose
    data[player] = { Coins = 0, Owned = {}, Rebirths = 0 }

    local stats = Instance.new("Folder")
    stats.Name = "leaderstats"
    stats.Parent = player
    local brainrots = Instance.new("IntValue")
    brainrots.Name = "Brainrots"
    brainrots.Parent = stats
    local rebirths = Instance.new("IntValue")
    rebirths.Name = "Rebirths"
    rebirths.Parent = stats

    -- chargement de la sauvegarde
    local ok, saved = pcall(function()
        return store:GetAsync("p_" .. player.UserId)
    end)
    if ok and type(saved) == "table" then
        local d = data[player]
        d.Coins = tonumber(saved.Coins) or 0
        d.Rebirths = tonumber(saved.Rebirths) or 0
        if type(saved.Owned) == "table" then
            for id, count in pairs(saved.Owned) do
                d.Owned[id] = tonumber(count) or 0
            end
        end
    end

    setStats(player, data[player])
    sendUpdate(player)
end)

local function save(player)
    local d = data[player]
    if not d then return end
    pcall(function()
        store:SetAsync("p_" .. player.UserId, {
            Coins = d.Coins,
            Owned = d.Owned,
            Rebirths = d.Rebirths,
        })
    end)
end

Players.PlayerRemoving:Connect(function(player)
    save(player)
    data[player] = nil
end)

game:BindToClose(function()
    for _, player in ipairs(Players:GetPlayers()) do
        save(player)
    end
end)

-- ===== Actions des joueurs =====
clickEvent.OnServerEvent:Connect(function(player)
    local d = data[player]
    if d then
        d.Coins += clickValue(d)
    end
end)

buyEvent.OnServerEvent:Connect(function(player, id)
    local d = data[player]
    if not d or type(id) ~= "string" then return end
    for _, item in ipairs(SHOP) do
        if item.Id == id then
            local owned = d.Owned[id] or 0
            local cost = costOf(item, owned)
            if d.Coins >= cost then
                d.Coins -= cost
                d.Owned[id] = owned + 1
                setStats(player, d)
                sendUpdate(player)
            end
            return
        end
    end
end)

rebirthEvent.OnServerEvent:Connect(function(player)
    local d = data[player]
    if not d then return end
    local cost = rebirthCost(d)
    if d.Coins >= cost then
        d.Rebirths += 1
        d.Coins = 0
        d.Owned = {}
        setStats(player, d)
        sendUpdate(player)
    end
end)

-- ===== Boucle de revenu : chaque seconde, on ajoute les pieces/sec =====
local acc = 0
local autosave = 0
RunService.Heartbeat:Connect(function(dt)
    acc += dt
    if acc < 1 then return end
    acc -= 1
    autosave += 1

    for _, player in ipairs(Players:GetPlayers()) do
        local d = data[player]
        if d then
            d.Coins += perSec(d)
            setStats(player, d)
            sendUpdate(player)
        end
    end

    if autosave >= 60 then -- sauvegarde auto toutes les 60 s
        autosave = 0
        for _, player in ipairs(Players:GetPlayers()) do
            save(player)
        end
    end
end)
