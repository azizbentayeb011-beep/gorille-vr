--[[
    MANGO RUSH - decor et objets 3D
    Tout est construit avec des Parts et reutilise au lieu d'etre recree.
    La distance z de la logique devient -Z dans Roblox.
]]
local Lighting = game:GetService("Lighting")

local World = {}
World.__index = World

local CHUNK = 120
local CHUNKS = 7
local REBASE = 4000 -- on ramene le monde vers 0 pour garder des positions precises
local C = Color3.fromRGB
local MANGO = C(255, 160, 30)
local TRAIN_COLORS = { C(226, 74, 66), C(48, 126, 214), C(40, 168, 110), C(140, 84, 200) }
local HOUSE_COLORS = { C(244, 196, 120), C(236, 138, 108), C(126, 190, 186), C(238, 222, 190), C(178, 148, 204), C(240, 168, 84) }
local POWER_COLORS = { magnet = C(235, 60, 60), sneakers = C(60, 200, 100), double = C(70, 130, 255), jet = C(190, 90, 255) }

local function part(parent, size, cf, color, material, shape)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
    p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    p.Size = size
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    if shape then
        p.Shape = shape
    end
    p.CFrame = cf
    p.Parent = parent
    return p
end

local function at(x, y, z)
    return CFrame.new(x, y, z)
end

local function model(build)
    local m = Instance.new("Model")
    m.WorldPivot = CFrame.new()
    build(m)
    return m
end

function World.new(config, sim)
    local self = setmetatable({}, World)
    self.cfg, self.sim = config, sim
    self.origin = 0
    self.views, self.pools = {}, {}
    self.folder = Instance.new("Folder")
    self.folder.Name = "MangoWorld"
    self.folder.Parent = workspace
    self:setupLighting()
    self.chunks = {}
    for i = 1, CHUNKS do
        local m = self:buildChunk(i)
        m.Parent = self.folder
        self.chunks[i] = { model = m }
    end
    self:buildGuard()
    return self
end

function World:setupLighting()
    Lighting.ClockTime = 15.5
    Lighting.GeographicLatitude = 30
    Lighting.Brightness = 2.5
    Lighting.Ambient = C(110, 100, 110)
    Lighting.OutdoorAmbient = C(140, 130, 140)
    Lighting.GlobalShadows = true
    local air = Instance.new("Atmosphere")
    air.Density = 0.3
    air.Offset = 0.1
    air.Color = C(255, 224, 190)
    air.Decay = C(250, 170, 130)
    air.Haze = 1.4
    air.Parent = Lighting
end

-- ===== Decor =====
function World:buildChunk(index)
    local rng = Random.new(index * 97)
    local lw = self.cfg.LANE_WIDTH
    return model(function(m)
        part(m, Vector3.new(34, 2, CHUNK), at(0, -1.3, -CHUNK / 2), C(150, 134, 118), Enum.Material.Pebble)
        for side = -1, 1, 2 do
            part(m, Vector3.new(14, 3, CHUNK), at(side * 24, -0.5, -CHUNK / 2), C(214, 200, 176), Enum.Material.Concrete)
            part(m, Vector3.new(60, 2, CHUNK), at(side * 61, -0.6, -CHUNK / 2), C(112, 176, 84), Enum.Material.Grass)
        end
        for lane = -1, 1 do
            for z = 4, CHUNK - 4, 8 do
                part(m, Vector3.new(6.6, 0.3, 1.6), at(lane * lw, -0.2, -z), C(112, 78, 54), Enum.Material.Wood)
            end
            for side = -1, 1, 2 do
                part(m, Vector3.new(0.4, 0.35, CHUNK), at(lane * lw + side * 2.4, 0.05, -CHUNK / 2), C(190, 194, 204), Enum.Material.Metal)
            end
        end
        -- maisons, palmiers, lampadaires
        for side = -1, 1, 2 do
            local z = 0
            while z < CHUNK - 18 do
                local w = math.min(rng:NextInteger(22, 34), CHUNK - z)
                local h = rng:NextInteger(18, 46)
                local cx = side * 42
                part(m, Vector3.new(22, h, w - 2), at(cx, h / 2, -z - w / 2), HOUSE_COLORS[rng:NextInteger(1, #HOUSE_COLORS)])
                part(m, Vector3.new(24, 1.5, w), at(cx, h + 0.7, -z - w / 2), C(120, 74, 66))
                for y = 6, h - 5, 9 do
                    for wz = 6, w - 6, 9 do
                        part(m, Vector3.new(0.4, 4.5, 4), at(side * 30.9, y, -z - wz), C(70, 104, 138), Enum.Material.Glass)
                    end
                end
                z += w
            end
            for i = 0, 1 do
                local pz = -(20 + i * 60 + rng:NextInteger(0, 12))
                part(m, Vector3.new(1.3, 15, 1.3), at(side * 25, 8, pz), C(134, 94, 62), Enum.Material.Wood)
                for a = 0, 5 do
                    local leaf = at(side * 25, 15.5, pz) * CFrame.Angles(0, a * math.pi / 3, 0) * CFrame.Angles(-0.35, 0, 0)
                    part(m, Vector3.new(1.8, 0.3, 7), leaf * at(0, 0, -3.4), C(64, 156, 74))
                end
                for a = 0, 2 do
                    local r = a * math.pi * 2 / 3
                    part(m, Vector3.new(1.3, 1.3, 1.3), at(side * 25 + math.cos(r), 14.6, pz + math.sin(r)), MANGO, nil, Enum.PartType.Ball)
                end
            end
            part(m, Vector3.new(0.6, 18, 0.6), at(side * 18.5, 9, -50), C(70, 74, 90), Enum.Material.Metal)
            part(m, Vector3.new(4, 0.6, 1.4), at(side * 17, 18, -50), C(255, 236, 180), Enum.Material.Neon)
        end
        -- un portique de signalisation de temps en temps, plus haut que le jetpack
        if index % 3 == 0 then
            for side = -1, 1, 2 do
                part(m, Vector3.new(1.4, 44, 1.4), at(side * 19, 22, -90), C(86, 92, 110), Enum.Material.Metal)
            end
            part(m, Vector3.new(40, 2.4, 2), at(0, 43, -90), C(86, 92, 110), Enum.Material.Metal)
            part(m, Vector3.new(18, 5, 0.8), at(0, 43, -88.8), C(36, 132, 86))
        end
    end)
end

-- Le gardien robot qui te poursuit quand tu trebuches
function World:buildGuard()
    self.guardNear = 0
    local k = 0.65 -- taille du robot
    self.guard = model(function(m)
        local dark, blue = C(50, 56, 74), C(66, 92, 160)
        local function piece(w, h, d, x, y, z, color, material)
            return part(m, Vector3.new(w, h, d) * k, at(x * k, y * k, z * k), color, material)
        end
        piece(4.4, 4, 2.6, 0, 4.6, 0, blue)
        piece(4.5, 0.7, 2.7, 0, 3.2, 0, dark)
        piece(2.6, 2, 2.4, 0, 7.7, 0, C(200, 206, 216), Enum.Material.Metal)
        piece(2, 0.6, 0.2, 0, 7.8, -1.25, C(255, 60, 60), Enum.Material.Neon)
        piece(3, 0.7, 3, 0, 9, 0, dark)
        self.guardLimbs = {}
        for side = -1, 1, 2 do
            table.insert(self.guardLimbs, { part = piece(1.5, 2.9, 1.5, side, 1.45, 0, dark), x = side * k, y = 2.9 * k, sign = side })
            table.insert(self.guardLimbs, { part = piece(1.2, 3.8, 1.3, side * 2.9, 4.6, 0, blue), x = side * 2.9 * k, y = 6.4 * k, sign = -side })
        end
    end)
end

-- ===== Objets de la course =====
local function buildTrain(cfg, cars, colorIndex, moving)
    local color = TRAIN_COLORS[colorIndex]
    local h = cfg.TRAIN_HEIGHT
    return model(function(m)
        for car = 0, cars - 1 do
            local len = cfg.CAR_LENGTH - 1
            local z = -(car * cfg.CAR_LENGTH + cfg.CAR_LENGTH / 2)
            part(m, Vector3.new(7.6, h - 2.2, len), at(0, 1.2 + (h - 2.2) / 2, z), color)
            part(m, Vector3.new(6.4, 1.2, len - 2), at(0, 0.7, z), C(52, 54, 64))
            part(m, Vector3.new(7.9, 1, len), at(0, h - 0.5, z), C(226, 228, 234))
            part(m, Vector3.new(7.8, 0.7, len), at(0, 3.6, z), C(250, 240, 220))
            for w = -1, 1 do
                part(m, Vector3.new(7.8, 2.8, 8), at(0, 7, z + w * 11.5), C(56, 78, 104), Enum.Material.Glass)
            end
        end
        -- face avant
        part(m, Vector3.new(6, 3.4, 0.5), at(0, 7.3, 0.3), C(40, 58, 80), Enum.Material.Glass)
        part(m, Vector3.new(7.7, 1.4, 0.8), at(0, 2, 0.2), C(255, 206, 60))
        for side = -1, 1, 2 do
            local lamp = if moving then C(255, 250, 200) else C(150, 60, 56)
            part(m, Vector3.new(1.3, 1.1, 0.4), at(side * 2.7, 4.2, 0.4), lamp, if moving then Enum.Material.Neon else nil)
        end
    end)
end

local function stripes(m, width, height, y, z)
    for i = 0, 5 do
        local w = width / 6
        part(m, Vector3.new(w, height, 0.7), at(-width / 2 + w * (i + 0.5), y, z), if i % 2 == 0 then C(232, 62, 54) else C(250, 250, 250))
    end
end

local BUILDERS = {
    train = function(cfg, o)
        return buildTrain(cfg, o.cars, o.color, o.moving)
    end,
    ramp = function(cfg)
        return model(function(m)
            local len, h = cfg.RAMP_LENGTH, cfg.TRAIN_HEIGHT
            local wedge = Instance.new("WedgePart")
            wedge.Anchored = true
            wedge.CanCollide, wedge.CanTouch, wedge.CanQuery = false, false, false
            wedge.Size = Vector3.new(7.6, h, len)
            wedge.CFrame = CFrame.new(0, h / 2, -len / 2) * CFrame.Angles(0, math.pi, 0)
            wedge.Color = C(255, 196, 50)
            wedge.Material = Enum.Material.Metal
            wedge.Parent = m
            local slope = CFrame.new(0, h / 2, -len / 2) * CFrame.Angles(math.atan2(h, len), 0, 0)
            for i = -1, 1 do
                part(m, Vector3.new(5.6, 0.25, 1.2), slope * at(0, 0.1, i * 5), C(60, 56, 60))
            end
        end)
    end,
    low = function(cfg)
        return model(function(m)
            local h = cfg.LOW_TOP
            stripes(m, 7.4, 1.5, h - 0.75, -0.75)
            for side = -1, 1, 2 do
                part(m, Vector3.new(0.7, h, 1.2), at(side * 3, h / 2, -0.75), C(70, 74, 90))
            end
        end)
    end,
    high = function(cfg)
        return model(function(m)
            local b, t = cfg.HIGH_BOTTOM, cfg.HIGH_TOP
            part(m, Vector3.new(7.4, t - b - 1.6, 0.8), at(0, (b + 1.6 + t) / 2, -0.75), C(38, 104, 190))
            stripes(m, 7.4, 1.6, b + 0.8, -0.75)
            -- fleche vers le bas : il faut glisser
            for side = -1, 1, 2 do
                part(m, Vector3.new(0.7, 2.4, 0.3), at(side * 0.7, 6.8, -0.2) * CFrame.Angles(0, 0, -side * 0.7), C(255, 255, 255))
                part(m, Vector3.new(0.7, t, 1), at(side * 3.9, t / 2, -0.75), C(70, 74, 90))
            end
        end)
    end,
    power = function(_, o)
        return model(function(m)
            local color = POWER_COLORS[o.power]
            local ball = part(m, Vector3.new(4.6, 4.6, 4.6), CFrame.new(), color, Enum.Material.ForceField, Enum.PartType.Ball)
            ball.Transparency = 0.1
            local white = C(255, 255, 255)
            if o.power == "magnet" then
                part(m, Vector3.new(2.6, 0.8, 0.8), at(0, 0.9, 0), color)
                for side = -1, 1, 2 do
                    part(m, Vector3.new(0.8, 1.6, 0.8), at(side * 0.9, 0, 0), color)
                    part(m, Vector3.new(0.8, 0.6, 0.8), at(side * 0.9, -1, 0), white)
                end
            elseif o.power == "sneakers" then
                part(m, Vector3.new(1.2, 0.5, 2.8), at(0, -0.7, 0), white)
                part(m, Vector3.new(1.1, 0.8, 2.6), at(0, -0.1, 0), color)
                part(m, Vector3.new(1.1, 1, 1.2), at(0, 0.7, 0.7), color)
            elseif o.power == "double" then
                for side = -1, 1, 2 do
                    part(m, Vector3.new(0.7, 3, 0.7), CFrame.Angles(0, 0, side * math.pi / 4), white)
                end
            else
                for side = -1, 1, 2 do
                    part(m, Vector3.new(1, 2, 1), at(side * 0.65, 0.2, 0), white)
                    part(m, Vector3.new(0.7, 0.8, 0.7), at(side * 0.65, -1.2, 0), C(255, 130, 30), Enum.Material.Neon)
                end
            end
        end)
    end,
    coin = function()
        local p = part(nil, Vector3.new(2, 2, 2), CFrame.new(), MANGO)
        local mesh = Instance.new("SpecialMesh")
        mesh.MeshType = Enum.MeshType.Sphere
        mesh.Scale = Vector3.new(0.85, 1.2, 0.7)
        mesh.Parent = p
        return p
    end,
}

local function poolKey(o)
    if o.kind == "train" then
        return `train{o.cars}{o.color}{o.moving and "m" or ""}`
    end
    return o.kind .. (o.power or "")
end

function World:spawn(o)
    local key = poolKey(o)
    local pool = self.pools[key]
    local inst = pool and table.remove(pool) or BUILDERS[o.kind](self.cfg, o)
    local view = { inst = inst, obj = o, key = key }
    self.views[o.id] = view
    if o.kind ~= "coin" and o.kind ~= "power" then
        self:placeObstacle(view)
    end
    inst.Parent = self.folder
end

function World:placeObstacle(view)
    local o = view.obj
    view.inst:PivotTo(CFrame.new(o.lane * self.cfg.LANE_WIDTH, 0, self:toWorld(self.sim:nearOf(o))))
end

function World:remove(o)
    local view = self.views[o.id]
    if view then
        self.views[o.id] = nil
        view.inst.Parent = nil
        self.pools[view.key] = self.pools[view.key] or {}
        table.insert(self.pools[view.key], view.inst)
    end
end

function World:toWorld(z)
    return self.origin - z
end

-- Nouvelle course
function World:reset(sim)
    for _, view in table.clone(self.views) do
        self:remove(view.obj)
    end
    self.sim = sim
    self.origin = 0
    self.guardNear = 0
    for _, chunk in self.chunks do
        chunk.index = nil
    end
end

function World:update(dt)
    local sim = self.sim
    local rebased = false
    if sim.z - self.origin > REBASE then
        self.origin += REBASE
        rebased = true
    end

    -- le decor tourne en boucle
    local first = math.floor(sim.z / CHUNK) - 1
    for i = first, first + CHUNKS - 1 do
        local chunk = self.chunks[i % CHUNKS + 1]
        if chunk.index ~= i or rebased then
            chunk.index = i
            chunk.model:PivotTo(CFrame.new(0, 0, self:toWorld(i * CHUNK)))
        end
    end

    local lw = self.cfg.LANE_WIDTH
    local now = os.clock()
    local player = Vector3.new(sim.x, sim.y + 2.5, self:toWorld(sim.z))
    local coins, frames = {}, {}
    for _, view in self.views do
        local o = view.obj
        if o.kind == "coin" or o.kind == "power" then
            local pos = Vector3.new(o.lane * lw, o.y, self:toWorld(o.z))
            if o.pull > 0 then
                pos = pos:Lerp(player, math.min(1, o.pull))
            end
            local cf = CFrame.new(pos) * CFrame.Angles(0, now * 3 - o.z * 0.05, 0)
            if o.kind == "coin" then
                table.insert(coins, view.inst)
                table.insert(frames, cf * CFrame.Angles(0, 0, 0.35))
            else
                view.inst:PivotTo(cf + Vector3.new(0, math.sin(now * 4) * 0.4, 0))
            end
        elseif o.moving or rebased then
            self:placeObstacle(view)
        end
    end
    workspace:BulkMoveTo(coins, frames, Enum.BulkMoveMode.FireCFrameChanged)
    self:updateGuard(dt)
end

function World:updateGuard(dt)
    local sim = self.sim
    local wanted = (sim.stumble > 0 or sim.dead or (sim.started and sim.time < 2.5)) and sim.powers.jet <= 0
    self.guardNear = math.clamp(self.guardNear + (if wanted then dt * 2.5 else -dt), 0, 1)
    if self.guardNear <= 0 then
        self.guard.Parent = nil
        return
    end
    self.guard.Parent = self.folder
    -- il court a cote du joueur pour ne pas le cacher
    local side = if sim.x > 2 then -1 else 1
    local back = 24 - self.guardNear * 20
    local cf = CFrame.new(sim.x + side * 4.5, 0, self:toWorld(sim.z - back)) * CFrame.Angles(0, if sim.dead then side * 0.9 else 0, 0)
    self.guard:PivotTo(cf)
    local swing = if sim.dead then 0 else math.sin(os.clock() * 14) * 0.9
    for _, limb in self.guardLimbs do
        limb.part.CFrame = cf * CFrame.new(limb.x, limb.y, 0) * CFrame.Angles(swing * limb.sign, 0, 0) * CFrame.new(0, -limb.part.Size.Y / 2, 0)
    end
end

return World
