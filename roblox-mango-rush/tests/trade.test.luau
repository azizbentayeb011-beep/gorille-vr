-- Lancer : luau tests/trade.test.luau   (depuis roblox-mango-rush)
local Config = require("../src/shared/Config")
local Trade = require("../src/shared/Trade")

local function data(coins, owned, more)
    local d = { Coins = coins, Owned = { ninja = true }, Gifts = {}, Passes = {}, Skin = "ninja", Cape = "" }
    for _, id in owned do d.Owned[id] = true end
    for k, v in more or {} do d[k] = v end
    return d
end
local function test(name, fn) fn(); print("ok  " .. name) end
local function start(A, B)
    local t = Trade.new("a", "b")
    return t, { a = A, b = B }, function(who, items, coins)
        Trade.offer(Config, t, who, items, coins, if who == "a" then A else B, if who == "a" then B else A)
    end
end
local function agree(t) Trade.accept(t, "a", true, t.version); return Trade.accept(t, "b", true, t.version) end

test("un echange simple, et la tenue portee est retiree", function()
    local A, B = data(500, { "or", "rouge" }, { Skin = "or", Cape = "rouge" }), data(1000, { "glace" })
    local t, datas, offer = start(A, B)
    offer("a", { "or", "rouge" }, 200); offer("b", { "glace" }, 50)
    assert(agree(t) and Trade.finish(Config, t, datas))
    assert(A.Coins == 350 and B.Coins == 1150 and A.Skin == "ninja" and A.Cape == "")
    assert(not A.Owned["or"] and not A.Owned.rouge and A.Owned.glace and B.Owned["or"] and B.Owned.rouge and not B.Owned.glace)
end)

test("changer son offre annule les deux accords", function()
    local t, datas, offer = start(data(0, { "or" }), data(900, {}))
    offer("a", { "or" }, 0); offer("b", {}, 900)
    local seen = t.version
    Trade.accept(t, "a", true, seen); offer("b", {}, 1)
    assert(not Trade.agreed(t)); assert(not Trade.accept(t, "b", true, t.version))
    assert(not Trade.accept(t, "a", true, seen), "accepte une ancienne offre") ; assert(not Trade.finish(Config, t, datas))
    assert(Trade.accept(t, "a", true, t.version)); assert(not Trade.accept(t, "a", false, t.version))
end)

test("ce qui ne s'echange pas est refuse", function()
    local A = data(100, { "createur", "cc", "neon", "volcan" }, { Gifts = { neon = true }, Passes = { volcan = true } })
    local t, _, offer = start(A, data(0, { "street" })); A.Owned.street = true
    offer("a", { "createur", "cc", "ninja", "neon", "volcan", "street", "dragon", "faux", 5, {} }, 1e9)
    assert(#t.offers.a.Items == 0 and t.offers.a.Coins == 100)
    for _, bad in { -5, 0 / 0, "x", {}, 2.7 } do offer("a", "x", bad); assert(t.offers.a.Coins == (if bad == 2.7 then 2 else 0)) end
    offer("a", nil, nil); assert(not agree(t), "echange vide")
    A.Owned["or"], A.Owned.glace, A.Owned.lagon, A.Owned.casual, A.Owned.soldat = true, true, true, true, true
    offer("a", { "or", "or", "glace", "lagon", "casual", "soldat" }, 0); assert(#t.offers.a.Items == Trade.MAX_ITEMS)
end)

test("rien ne se cree ni ne se perd si l'offre n'est plus possible", function()
    local A, B = data(500, { "or" }), data(0, {})
    local t, datas, offer = start(A, B)
    offer("a", { "or" }, 500); assert(agree(t)); A.Coins = 499
    assert(not Trade.finish(Config, t, datas) and A.Coins == 499 and B.Coins == 0 and A.Owned["or"] and not B.Owned["or"])
    A.Coins = 500; B.Owned["or"] = true; assert(not Trade.finish(Config, t, datas) and A.Coins == 500)
end)
print("4 tests reussis")
