-- Lancer : luau tests/sim.test.luau   (depuis roblox-mango-rush)
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/Sim")

local function newSim(seed, boards)
    math.randomseed(seed)
    return Sim.new(Config, {
        rng = math.random,
        boards = boards or 0,
        durations = { magnet = 8, sneakers = 8, double = 10, jet = 6 },
    })
end

local function empty(sim) -- piste vide
    sim.obstacles, sim.pickups, sim.nextRow = {}, {}, math.huge
    return sim
end

local function run(sim, seconds, dt)
    for _ = 1, math.floor(seconds / (dt or 1 / 60)) do
        sim:step(dt or 1 / 60)
    end
end

local count = 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if not ok then
        error("ECHEC " .. name .. " : " .. tostring(err), 0)
    end
    count += 1
    print("ok  " .. name)
end

test("la barriere basse tue, sauf si on saute", function()
    local s = empty(newSim(1)); s:addObstacle("low", 0, 45, 1.5, 0, Config.LOW_TOP)
    run(s, 2); assert(s.dead)
    s = empty(newSim(1)); s:addObstacle("low", 0, 45, 1.5, 0, Config.LOW_TOP)
    run(s, 0.75); s:jump(); run(s, 1); assert(not s.dead)
end)

test("la barriere haute tue, sauf si on glisse", function()
    for _, mode in { "rien", "saut", "glisse" } do
        local s = empty(newSim(1)); s:addObstacle("high", 0, 45, 1.5, Config.HIGH_BOTTOM, Config.HIGH_TOP)
        run(s, 0.75)
        if mode == "saut" then s:jump() elseif mode == "glisse" then s:slide() end
        run(s, 1); assert(s.dead == (mode ~= "glisse"), mode)
    end
end)

test("la rampe mene sur le toit, puis on retombe", function()
    local s = empty(newSim(1))
    s:addObstacle("ramp", 0, 40, 16, 0, 11); s:addObstacle("train", 0, 56, 80, 0, 11)
    run(s, 2); assert(not s.dead and math.abs(s.y - 11) < 0.01, s.y)
    run(s, 2.5); assert(not s.dead and s.y == 0)
end)

test("les super baskets montent sur un train", function()
    local s = empty(newSim(1)); s:addObstacle("train", 0, 60, 120, 0, 11)
    s.powers.sneakers = 8; run(s, 0.95); s:jump(); run(s, 1.2)
    assert(not s.dead and s.y == 11, s.y)
end)

test("cogner un cote : trebuche puis attrape", function()
    local s = empty(newSim(1)); s:addObstacle("train", 1, 20, 400, 0, 11)
    run(s, 1); s:move(1); run(s, 0.5)
    assert(not s.dead and s.stumble > 0 and s.lane == 0)
    s:move(1); run(s, 0.5); assert(s.dead and s.deathReason == "caught")
end)

test("le skate sauve une fois et se consomme", function()
    local s = empty(newSim(1, 1)); s:addObstacle("train", 0, 60, 40, 0, 11)
    assert(s:useBoard() and not s:useBoard() and s.boards == 0)
    run(s, 2); assert(not s.dead and s.board == 0)
    s:addObstacle("train", 0, s.z + 150, 40, 0, 11); run(s, 4); assert(s.dead)
end)

test("un train mobile rencontre le joueur a z et s'avance", function()
    local s = empty(newSim(1)); local o = s:addObstacle("train", 0, 100, 40, 0, 11, { moving = true })
    assert(s:nearOf(o) == 150); run(s, 4)
    assert(s.dead and math.abs(s.z - 100) < 1, s.z)
end)

test("aimant : ramasse les mangues des autres couloirs", function()
    local s = empty(newSim(1)); s:addPickup("coin", 1, 40, 2.5); s:addPickup("coin", -1, 42, 2.5)
    run(s, 2); assert(s.coins == 0)
    s:addPickup("coin", 1, s.z + 40, 2.5); s.powers.magnet = 8; run(s, 2); assert(s.coins == 1)
end)

test("score x2", function()
    local a, b = empty(newSim(1)), empty(newSim(1)); b.powers.double = 10
    run(a, 2); run(b, 2); assert(math.abs(b.score - 2 * a.score) < 0.01)
end)

-- Un robot suit le couloir sur : il doit toujours pouvoir survivre.
local function playBot(seed, seconds)
    local s = newSim(seed)
    local handled
    while s.time < seconds and not s.dead do
        local row
        for _, r in s.pathLog do
            if r.z + 2 > s.z then row = r; break end
        end
        if s.lane ~= row.lane and s.powers.jet <= 0 then
            s:move(math.sign(row.lane - s.lane))
        end
        if row ~= handled and row.z - s.z < s.speed * 0.18 and s.powers.jet <= 0 then
            handled = row
            if row.kind == "low" then s:jump() elseif row.kind == "high" then s:slide() end
        end
        s:step(1 / 60)
        assert(#s.obstacles < 80 and #s.pickups < 400, "trop d'objets")
        s:drainEvents()
    end
    return s
end

test("100 pistes de 5 minutes sont toutes franchissables", function()
    local died, coins, worst = 0, 0, 0
    for seed = 1, 100 do
        local s = playBot(seed, 300)
        if s.dead then
            died += 1
            print(("  graine %d : mort a z=%.0f t=%.0f couloir=%d y=%.1f (%s)"):format(seed, s.z, s.time, s.lane, s.y, s.deathReason))
        end
        coins += s.coins
        worst = math.max(worst, s.coins / s.time)
    end
    print(("  mangues/partie %.0f, max %.1f par seconde"):format(coins / 100, worst))
    assert(died == 0, died .. " morts")
end)

test("les objets ne se chevauchent pas dans un couloir", function()
    for seed = 1, 100 do
        local s = newSim(seed); s.cfg = table.clone(Config); s.cfg.VIEW = 20000; s:generate()
        for lane = -1, 1 do
            local last = 0
            for _, o in s.obstacles do
                if o.lane == lane then
                    assert(o.z >= last, "chevauchement"); last = o.z + o.len
                end
            end
        end
    end
end)

print(count .. " tests reussis")
