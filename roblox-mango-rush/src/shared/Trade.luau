--[[
    Regles d'un echange entre deux joueurs (le serveur les applique).
    Chacun pose des objets et des pieces. Le moindre changement annule les deux "J'accepte" :
    personne ne peut changer son offre au dernier moment.
]]
local Trade = {}

Trade.MAX_ITEMS = 4
Trade.MAX_COINS = 1000000
Trade.COUNTDOWN = 3 -- secondes entre les deux "J'accepte" et l'echange

-- Un objet s'echange s'il a ete gagne avec les pieces du jeu :
-- ni la cape Creator, ni les cadeaux du createur, ni ce qui est paye en Robux
function Trade.allowed(cfg, data, id)
    local item = cfg.item(id)
    return item ~= nil and not item.Creator and not item.Gift and item.Price > 0 and data.Owned[id] == true
        and not (data.Gifts and data.Gifts[id]) and not (data.Passes and data.Passes[id])
end

function Trade.new(a, b)
    return {
        offers = { [a] = { Items = {}, Coins = 0 }, [b] = { Items = {}, Coins = 0 } },
        other = { [a] = b, [b] = a },
        ready = {},
        version = 0, -- change a chaque modification
    }
end

-- Remplace l'offre de "who". Ce qui n'est pas permis est ignore.
function Trade.offer(cfg, trade, who, items, coins, data, otherData)
    local list, seen = {}, {}
    for _, id in if type(items) == "table" then items else {} do
        if type(id) == "string" and not seen[id] and #list < Trade.MAX_ITEMS and Trade.allowed(cfg, data, id) and not cfg.owns(otherData, id) then
            seen[id] = true
            table.insert(list, id)
        end
    end
    if type(coins) ~= "number" or coins ~= coins then
        coins = 0
    end
    trade.offers[who] = { Items = list, Coins = math.floor(math.clamp(coins, 0, math.max(0, math.min(data.Coins, Trade.MAX_COINS)))) }
    table.clear(trade.ready)
    trade.version += 1
end

function Trade.empty(trade)
    for _, offer in trade.offers do
        if #offer.Items > 0 or offer.Coins > 0 then
            return false
        end
    end
    return true
end

-- "J'accepte", pour la version que le joueur a sous les yeux. Renvoie vrai si les deux sont d'accord.
function Trade.accept(trade, who, yes, version)
    trade.ready[who] = nil
    if yes == true and version == trade.version and not Trade.empty(trade) then
        trade.ready[who] = true
    end
    return Trade.agreed(trade)
end

function Trade.agreed(trade)
    for who in trade.offers do
        if not trade.ready[who] then
            return false
        end
    end
    return true
end

-- Derniere verification, puis l'echange d'un seul coup. datas : [joueur] = ses donnees
function Trade.finish(cfg, trade, datas)
    if not Trade.agreed(trade) then
        return false
    end
    for who, offer in trade.offers do
        local data, otherData = datas[who], datas[trade.other[who]]
        if data.Coins < offer.Coins then
            return false
        end
        for _, id in offer.Items do
            if not Trade.allowed(cfg, data, id) or cfg.owns(otherData, id) then
                return false
            end
        end
    end
    for who, offer in trade.offers do
        local data, otherData = datas[who], datas[trade.other[who]]
        data.Coins -= offer.Coins
        otherData.Coins += offer.Coins
        for _, id in offer.Items do
            data.Owned[id] = nil
            otherData.Owned[id] = true
            if data.Skin == id then -- il le portait : retour a la tenue de base
                data.Skin = "ninja"
            elseif data.Cape == id then
                data.Cape = ""
            end
        end
    end
    return true
end

return Trade
