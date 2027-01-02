-- Lancer : luau tests/sim.test.luau   (depuis roblox-mango-rush)
-- Plus vite, en 4 parts a lancer en meme temps : luau tests/sim.test.luau -a 1 4   (puis 2 4, 3 4, 4 4)
local part, parts = ...
part, parts = tonumber(part) or 1, tonumber(parts) or 1
local Config = require("../src/shared/Config")
local Sim = require("../src/shared/Sim")

local function newSim(seed, config)
    math.randomseed(seed)
    return Sim.new(config or Config, {
        rng = math.random,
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

local count, seen = 0, 0
local function test(name, fn)
    seen += 1
    if seen % parts ~= part % parts then
        return
    end
    local ok, err = pcall(fn)
    if not ok then
        error("ECHEC " .. name .. " : " .. tostring(err), 0)
    end
    count += 1
    print("ok  " .. name)
end

local function missed(s) return s.dead or s.bumps > 0 end

test("la barriere basse cogne, sauf si on saute", function()
    for _, mode in { "rien", "glisse", "saut" } do
        local s = empty(newSim(1)); s:addObstacle("low", 0, 45, Config.BARRIER_LENGTH, 0, Config.LOW_TOP)
        run(s, 0.75)
        if mode == "saut" then s:jump() elseif mode == "glisse" then s:slide() end
        run(s, 1); assert(missed(s) == (mode ~= "saut"), mode)
    end
end)

test("la barriere haute cogne, sauf si on glisse ou si on saute", function()
    for _, mode in { "rien", "saut", "glisse" } do
        local s = empty(newSim(1)); s:addObstacle("high", 0, 45, Config.BARRIER_LENGTH, Config.HIGH_BOTTOM, Config.HIGH_TOP)
        run(s, 0.75)
        if mode == "saut" then s:jump() elseif mode == "glisse" then s:slide() end
        run(s, 1); assert(missed(s) == (mode == "rien"), mode)
    end
end)

test("rater une barriere : un choc et on continue, au deuxieme on perd", function()
    for _, kind in { "low", "high" } do
        for _, base in { 0, 11 } do
            local s = empty(newSim(1))
            if base > 0 then s:addPlatform(0, -10, 6); s.y = 11 end
            local function add(z) s:addObstacle(kind, 0, z, Config.BARRIER_LENGTH, if kind == "low" then base else base + Config.HIGH_BOTTOM, base + (if kind == "low" then Config.LOW_TOP else Config.HIGH_TOP), { base = base }) end
            add(45); run(s, 2)
            assert(not s.dead and not s.stopped and s.bumped and s.warned and s.lane == 0 and s.y == base and s.passing == nil and s.grounded)
            add(s.z + 30); run(s, 1); assert(s.dead and s.deathReason == "crash")
        end
    end
    -- un train de cote puis une barriere : ca fait deux
    local s = empty(newSim(1)); s:addObstacle("train", 1, 20, 100, 0, 11); run(s, 1); s:move(1); run(s, 1.5); assert(not s.dead and s.bumped)
    s:addObstacle("low", 0, s.z + 30, 1.4, 0, 3.5); run(s, 1); assert(s.dead)
end)

test("on se pose sur une barriere, et on peut en resauter sur un train", function()
    local function pose(kind, bottom, top)
        local s = empty(newSim(1)); s:addObstacle(kind, 0, 60, Config.BARRIER_LENGTH, bottom, top)
        -- retombe pile sur la barriere
        s.z, s.y, s.vy, s.grounded = 57, top + 1.5, -25, false
        for _ = 1, 60 do
            s:step(1 / 120)
            if s.grounded then return s end
        end
        return s
    end
    local s = pose("low", 0, Config.LOW_TOP)
    assert(not s.dead and s.y == Config.LOW_TOP, s.y)
    s:addObstacle("train", 0, s.z + 16, 120, 0, 11)
    s:jump(); run(s, 1); assert(not s.dead and s.y == 11, s.y)
    s = pose("high", Config.HIGH_BOTTOM, Config.HIGH_TOP)
    assert(not s.dead and s.y == Config.HIGH_TOP, s.y)
    run(s, 1); assert(not s.dead and s.y == 0)
end)

test("toutes les barrieres se sautent, a toutes les vitesses", function()
    for _, kind in { "low", "high" } do
        for _, age in { 0, 60, 200 } do
            local top = if kind == "low" then Config.LOW_TOP else Config.HIGH_TOP
            local s = empty(newSim(1)); s.time = age
            run(s, 0.1)
            s:addObstacle(kind, 0, s.z + s.speed * 0.3, Config.BARRIER_LENGTH, if kind == "low" then 0 else Config.HIGH_BOTTOM, top)
            s:jump(); run(s, 1.2)
            assert(not missed(s) and s.y == 0, kind .. " " .. age)
        end
    end
end)

test("en l'air aucune barriere ne cogne, et un saut un peu en retard compte", function()
    for _, kind in { "low", "high" } do
        for _, speed in { 45, 110, 140 } do
            for frames = 0, 12 do
                local s = empty(newSim(1)); s.cfg = setmetatable({ ACCEL = 0, START_SPEED = speed, MAX_SPEED = speed }, { __index = Config }); s.cruise, s.speed = speed, speed
                s:addObstacle(kind, 0, 40, Config.BARRIER_LENGTH, if kind == "low" then 0 else Config.HIGH_BOTTOM, if kind == "low" then Config.LOW_TOP else Config.HIGH_TOP)
                while s.z < 40 do s:step(1 / 120) end
                for _ = 1, frames do s:step(1 / 120) end
                s:jump(); run(s, 1)
                if frames <= 7 then assert(not missed(s), `{kind} {speed} {frames}`) elseif frames >= 11 then assert(s.bumps == 1 and not s.dead) end
            end
        end
    end
    -- changer de couloir en sautant par-dessus une barriere
    local s = empty(newSim(1)); s:addObstacle("high", 1, 20, 1.4, Config.HIGH_BOTTOM, Config.HIGH_TOP); while s.z < 17 do s:step(1 / 120) end s:jump(); s:move(1); run(s, 1); assert(not missed(s) and s.lane == 1)
end)

-- Duree pendant laquelle on peut appuyer sur saut et passer, a 60 images par seconde
test("sauter une barriere est facile : il y a de la marge", function()
    for _, kind in { "low", "high" } do
        for _, speed in { 45, 100, 165 } do
            local good = 0
            for early = 1, 60 do
                local s = empty(newSim(1)); s.cfg = setmetatable({ ACCEL = 0, START_SPEED = speed, MAX_SPEED = speed }, { __index = Config }); s.cruise, s.speed = speed, speed
                s:addObstacle(kind, 0, early / 60 * speed, Config.BARRIER_LENGTH, if kind == "low" then 0 else Config.HIGH_BOTTOM, if kind == "low" then Config.LOW_TOP else Config.HIGH_TOP)
                s:jump(); run(s, 1.5)
                good += if missed(s) then 0 else 1
            end
            print(("  %s a %d : %.2f s de marge"):format(kind, speed, good / 60))
            assert(good / 60 >= 0.7)
        end
    end
end)

test("la rampe mene sur le toit, puis on retombe", function()
    local s = empty(newSim(1))
    s:addObstacle("ramp", 0, 40, 16, 0, 11); s:addObstacle("train", 0, 56, 80, 0, 11)
    run(s, 2); assert(not s.dead and math.abs(s.y - 11) < 0.01, s.y)
    run(s, 2.5); assert(not s.dead and s.y == 0)
end)

test("le rouge part 4 secondes apres un choc, et le choc est oublie", function()
    local s = empty(newSim(1))
    local function low() s:addObstacle("low", 0, s.z + 30, Config.BARRIER_LENGTH, 0, Config.LOW_TOP) end
    low(); run(s, 1); assert(s.bumped and s.warned and not s.dead)
    run(s, 2.8); assert(s.warned); run(s, 1.3); assert(not s.bumped and not s.warned, "encore rouge")
    low(); run(s, 1); assert(not s.dead and s.warned and s.bumps == 2); low(); run(s, 1); assert(s.dead)
    -- lave : apres le dernier rebond, ca reste rouge
    s = empty(newSim(1)); s.bounces = Config.LAVA_BOUNCES; low(); run(s, 6); assert(not s.bumped and s.warned)
end)

test("cogner un train de cote : une fois on continue, deux fois on perd", function()
    local s = empty(newSim(1)); s:addObstacle("train", 1, 20, 400, 0, 11)
    run(s, 1); s:move(1); run(s, 1)
    assert(not s.dead and s.lane == 0 and s.bumped and not s.stopped)
    s:move(1); run(s, 0.5); assert(s.dead and s.deathReason == "crash")
    -- une barriere de cote repousse, sans compter
    s = empty(newSim(1)); s:addObstacle("low", 1, 20, 400, 0, 3.5)
    for _ = 1, 3 do run(s, 1); s:move(1); run(s, 0.5) end
    assert(not s.dead and not s.bumped)
end)

test("un train en pleine face : perdu tout de suite, au sol comme en l'air", function()
    for lane = -1, 1 do
        local s = empty(newSim(1)); s.lane, s.x = lane, lane * Config.LANE_WIDTH
        s:addObstacle("train", lane, 45, 80, 0, 11); run(s, 2)
        assert(s.dead and s.deathReason == "crash" and not s.bumped)
        s = empty(newSim(1)); s:addObstacle("train", 0, 45, 80, 0, 11); run(s, 0.7); s:jump(); run(s, 1); assert(s.dead)
    end
end)

test("un train mobile rencontre le joueur a z et s'avance", function()
    local s = empty(newSim(1)); local o = s:addObstacle("train", 0, 100, 40, 0, 11, { moving = true })
    s.bumped = -1 -- deja cogne une fois
    assert(s:nearOf(o) == 150); run(s, 4)
    assert(s.dead and math.abs(s.z - 100) < 1, s.z)
end)

test("toucher une piece arrete le minuteur mais la course continue", function()
    local s = empty(newSim(1)); s:addPickup("coin", 0, 45, 2.5); run(s, 3)
    assert(not s.dead and s.stopped and s.clean > 0.8 and s.clean < 1.1, s.clean)
    local t, z = s.clean, s.z
    s:addPickup("coin", 0, s.z + 30, 2.5); run(s, 2)
    assert(s.clean == t and s.z > z and not s.dead, "deuxieme piece")
    s:addObstacle("train", 0, s.z + 20, 40, 0, 11); run(s, 2)
    assert(s.dead and s.clean == t)
end)

test("une piece dans un autre couloir ne touche pas", function()
    local s = empty(newSim(1)); s:addPickup("coin", 1, 45, 2.5); s:addPickup("coin", -1, 45, 2.5)
    run(s, 2); assert(not s.stopped)
end)

test("piece basse : sauter ; pieces hautes : glisser", function()
    for _, case in { { "low", "saut" }, { "high", "glisse" } } do
        for _, mode in { "rien", "saut", "glisse" } do
            local s = empty(newSim(1))
            s.rng = function() return if case[1] == "low" then 0 else 0.9 end
            assert(s:addCoinHurdle(0, 45) == case[1])
            run(s, 0.75)
            if mode == "saut" then s:jump() elseif mode == "glisse" then s:slide() end
            run(s, 1); assert(s.stopped == (mode ~= case[2]), case[1] .. " " .. mode)
        end
    end
end)

test("plus aucun bonus sur la piste : seulement des pieces", function()
    local s = newSim(3)
    while s.z < 6000 do
        s.obstacles = {}; s:step(1 / 30)
        for _, p in s.pickups do assert(p.kind == "coin", p.kind) end
    end
end)

-- Un robot suit le couloir sur : il doit toujours pouvoir survivre.
local function playBot(seed, seconds, delay, config)
    local s = newSim(seed, config)
    local handled, current, passed
    while s.time < seconds and not s.dead and not s.stopped do
        local row
        for _, r in s.pathLog do
            if r.z + 2 > s.z then row = r; break end
        end
        -- delay : temps de reaction avant de changer de couloir
        if s.lane ~= row.lane and s.z > (passed or 0) + s.speed * (delay or 0) then
            s:move(math.sign(row.lane - s.lane))
        end
        if row ~= current then
            current, passed = row, s.z
        end
        if row ~= handled and row.z - s.z < s.speed * 0.18 then
            handled = row
            if row.kind == "low" then s:jump() elseif row.kind == "high" then s:slide() end
        end
        s:step(1 / 60)
        assert(#s.obstacles < 80 and #s.pickups < (if s.cfg.DENSE then 700 else 400), "trop d'objets")
        s:drainEvents()
    end
    return s
end

for _, delay in { 0, 0.3 } do
    test(`100 pistes de 5 minutes sans toucher une piece (reaction {delay} s)`, function()
        local died = 0
        for seed = 1, 100 do
            local s = playBot(seed, 300, delay)
            if missed(s) or s.stopped then
                died += 1
                print(("  graine %d : mort a z=%.0f t=%.0f couloir=%d y=%.1f (%s)"):format(seed, s.z, s.time, s.lane, s.y, s.deathReason or "piece"))
            end
        end
        assert(died == 0, died .. " morts")
    end)
end

for i = 2, #Config.MODES do
    local mode = Config.MODES[i]
    test(`mode {mode.Name} : 60 pistes de 3 minutes, toujours un passage`, function()
        for seed = 1, 60 do
            local s = playBot(seed, 180, 0.25, mode)
            assert(not missed(s) and not s.stopped, ("graine %d z=%.0f t=%.0f %s"):format(seed, s.z, s.time, if s.dead then "mort" else "piece"))
        end
    end)
end

test("tous les modes accelerent pendant la course", function()
    for _, mode in Config.MODES do
        local seen, s = mode.START_SPEED, nil
        for k = 1, 3 do
            s = playBot(1, 10 * k, 0.25, mode)
            assert(s.speed >= seen + 6, mode.Name .. " " .. s.speed); seen = s.speed
        end
        print(("  %s : %d -> %d en 30 s, maximum %d"):format(mode.Name, mode.START_SPEED, s.speed, mode.MAX_SPEED))
    end
end)

local Lave = Config.mode("lave")
test("sol en lave : on part sur un train, la lave tue, tomber d'un toit aussi", function()
    local s = newSim(1, Lave)
    run(s, 1); assert(not s.dead and s.y == Config.TRAIN_HEIGHT)
    run(s, 20); assert(s.dead)
    for seed = 1, 50 do -- sans rien faire, on finit toujours dans la lave (ou contre un train)
        s = newSim(seed, Lave); run(s, 20); assert(s.dead)
    end
    s = newSim(2, Lave); s.obstacles, s.pickups, s.nextRow = {}, {}, math.huge
    local bounces = 0
    while not s.dead and s.time < 10 do
        s:step(1 / 60)
        for _, e in s:drainEvents() do bounces += if e.kind == "lavaBounce" then 1 else 0 end
    end
    assert(bounces == 2 and s.deathReason == "lava" and not s.stopped, "deux rebonds, puis perdu")
end)

test("sol en lave : un rebond permet de remonter sur un train, devant ou a cote", function()
    for lane = 0, 1 do
        local s = newSim(2, Lave); s.obstacles, s.pickups, s.nextRow = {}, {}, math.huge
        s:addPlatform(lane, 32, 6)
        while s.bounces == 0 do s:step(1 / 60) end
        s:move(lane); run(s, 1.2)
        assert(not s.dead and s.y == Config.TRAIN_HEIGHT and s.grounded and s.bounces == 1 and not s.bumped, "couloir " .. lane)
    end
end)

test("sol en lave : une piece arrete le minuteur sans tuer", function()
    local s = newSim(3, Lave); s.pickups = {}
    s:addPickup("coin", 0, 30, Config.TRAIN_HEIGHT + 2.5)
    run(s, 1); assert(s.stopped and not s.dead)
end)

test("obstacles difficiles : de plus en plus de murs et de doubles barrieres, dans tous les modes", function()
    for i, mode in Config.MODES do
        if mode.LAVA then continue end
        local walls = { 0, 0 } -- au debut, puis loin
        for seed = 1, 30 do
            local s = newSim(seed, mode); s.cfg = setmetatable({ VIEW = 9000 }, { __index = mode }); s:generate()
            local rows = {}
            for _, o in s.obstacles do
                if (o.base or -1) == 0 and (o.kind == "low" or o.kind == "high") then rows[o.z] = (rows[o.z] or 0) + 1 end
            end
            for z, n in rows do if n == 3 then walls[if z < 4500 then 1 else 2] += 1 end end
        end
        print("  murs de barrieres, " .. mode.Name .. " :", walls[1], "puis", walls[2])
        assert(walls[1] > 60 and walls[2] > walls[1] * 1.1)
    end
end)

test("figures : trois rangees, allee de pieces, bouquet et trois rampes apparaissent toutes", function()
    local seen = { rampes = 0, rangees = 0, allee = 0 }
    for seed = 1, 20 do
        local s = newSim(seed); s.cfg = setmetatable({ VIEW = 9000 }, { __index = Config }); s:generate()
        local rows, coins = {}, {}
        for _, o in s.obstacles do
            if (o.base or 0) == 0 then
                local key = o.kind .. o.z; rows[key] = (rows[key] or 0) + 1
                if rows[key] == 3 and o.kind == "ramp" then seen.rampes += 1 elseif rows[key] == 3 and o.kind ~= "train" then seen.rangees += 1 end
            end
        end
        for _, p in s.pickups do coins[p.z] = (coins[p.z] or 0) + (if p.y == 2.5 and p.lane ~= 0 then 1 else 0); if coins[p.z] == 2 then seen.allee += 1 end end
    end
    print("  figures :", seen.rampes, "triples rampes,", seen.rangees, "rangees,", seen.allee, "paires de pieces")
    assert(seen.rampes > 10 and seen.rangees > 100 and seen.allee > 200)
end)

-- Ce qui est pose sur les trains (barrieres et pieces) doit toujours pouvoir s'eviter
test("toits des trains : des pieces et des barrieres, toutes evitables", function()
    local H = Config.TRAIN_HEIGHT
    local count = { coin = 0, low = 0, high = 0 }
    for seed = 1, 200 do
        for _, speed in { 45, 70, 90, 110 } do
            local s = empty(newSim(seed)); s.cfg = table.clone(Config)
            s.cfg.START_SPEED, s.cfg.ACCEL, s.cruise, s.speed = speed, 0, speed, speed
            s.nextRow, s.lane = 1e9, 0
            s:addTrain(0, 90, true)
            local todo = {}
            for _, p in s.pickups do
                count.coin += 1
                table.insert(todo, { z = p.z - 4, low = p.y < H + 3, next = p.z + 9 })
            end
            for _, o in s.obstacles do
                if o.base == H then
                    count[o.kind] += 1
                    table.insert(todo, { z = o.z - 1, low = o.kind == "low", next = o.z + 9 })
                end
            end
            assert(#todo >= 1, "toit vide")
            table.sort(todo, function(a, b) return a.z < b.z end)
            local done = 0
            while s.z < s.busy[0] + 60 do
                for _, p in todo do
                    if p.z + 4 > done and p.z - s.z < speed * 0.16 and s.y > H - 1 then
                        if p.low then s:jump() else s:slide() end
                        done = p.next
                    end
                end
                s:step(1 / 60); s:drainEvents()
                assert(not missed(s) and not s.stopped, ("graine %d vitesse %d z=%.0f y=%.1f"):format(seed, speed, s.z, s.y))
            end
        end
    end
    print("  sur les toits :", count.coin, "pieces,", count.low, "barrieres basses,", count.high, "hautes")
    assert(count.coin > 0 and count.low > 100 and count.high > 100)
end)

test("barriere sur un train : il faut le bon geste, et cogner de cote repousse", function()
    for _, kind in { "low", "high" } do
        for _, mode in { "rien", "saut", "glisse" } do
            local s = empty(newSim(1)); s:addPlatform(0, -10, 6); s.y = 11
            s.rng = function() return if kind == "low" then 0 else 0.9 end
            assert(s:addBarrier(0, 45, 11).kind == kind)
            run(s, 0.8)
            if mode == "saut" then s:jump() elseif mode == "glisse" then s:slide() end
            -- comme au sol : toutes se sautent, la haute se glisse aussi
            run(s, 1); assert(missed(s) == (mode == "rien" or (kind == "low" and mode == "glisse")), kind .. " " .. mode)
        end
    end
    local s = empty(newSim(1)); s:addPlatform(0, -10, 6); s:addPlatform(1, -10, 6); s.y = 11
    s:addBarrier(1, 20, 11).len = 60; run(s, 0.7); s:move(1); run(s, 0.5)
    assert(not s.dead and s.lane == 0 and s.y == 11)
    -- au sol, a cote d'un train, la barriere du toit ne gene pas
    s = empty(newSim(1)); s:addBarrier(0, 45, 11); run(s, 2); assert(not missed(s))
end)

test("sol en lave : des barrieres rouges sur les trains du chemin", function()
    local low, high = 0, 0
    for seed = 1, 20 do
        local s = newSim(seed, Lave); s.cfg = table.clone(Lave); s.cfg.VIEW = 5000; s:generate()
        for _, o in s.obstacles do
            if o.kind == "low" then low += 1 elseif o.kind == "high" then high += 1 end
            assert(o.kind == "train" or o.base == 11, "barriere dans la lave")
        end
    end
    assert(low > 50 and high > 50)
end)

test("sol en lave : beaucoup de pieces a esquiver", function()
    local coins, far = 0, 0
    for seed = 1, 20 do
        local s = newSim(seed, Lave); s.cfg = table.clone(Lave); s.cfg.VIEW = 5000; s:generate()
        for _, p in s.pickups do
            coins += 1
            assert(p.y > 11, "piece dans la lave")
        end
        far += 5000
    end
    print(("  %.1f pieces tous les 100 metres"):format(coins / far * 100))
    assert(coins / far * 100 > 9)
end)

test("impossible : bien plus de pieces que les autres modes", function()
    local function density(mode)
        local coins = 0
        local s = newSim(5, mode)
        while s.z < 12000 do
            s.obstacles = {}; s:step(1 / 30)
            for _, e in s:drainEvents() do
                if e.kind == "spawn" and e.obj.kind == "coin" then coins += 1 end
            end
        end
        return coins / s.z * 100
    end
    local hard, normal = density(Config.mode("impossible")), density(Config.mode("normal"))
    print(("  %.1f pieces tous les 100 metres (normal : %.1f)"):format(hard, normal))
    assert(hard > normal * 1.8 and hard > 20, hard)
end)

test("sans bouger, on perd vite", function()
    local total = 0
    for seed = 1, 100 do
        local s = newSim(seed)
        while not s.dead and s.time < 60 do s:step(1 / 60); s:drainEvents() end
        total += s.time
    end
    print(("  temps moyen sans rien faire : %.1f s"):format(total / 100))
    assert(total / 100 < 15)
end)

test("les objets ne se chevauchent pas dans un couloir", function()
    for seed = 1, 100 do
        local s = newSim(seed); s.cfg = table.clone(Config); s.cfg.VIEW = 20000; s:generate()
        for lane = -1, 1 do
            local last = 0
            for _, o in s.obstacles do
                if o.lane == lane and (o.base or 0) == 0 then
                    assert(o.z >= last, "chevauchement"); last = o.z + o.len
                end
            end
        end
    end
end)

print(count .. " tests reussis")
