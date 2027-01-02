--[[
    COIN RUNNER - personnage humain anime
    Cree les morceaux du corps (voir Body) et les place a chaque image selon
    une pose : des angles d'articulations, sans animation Roblox.
]]
local AssetService = game:GetService("AssetService")
local Body = require(script.Parent:WaitForChild("Body"))

local Human = {}
Human.__index = Human

local function prepare(p)
    p.Anchored = true
    p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
end

-- Roblox limite la memoire des maillages fabriques par le jeu : un maillage modifiable compte toujours pour
-- 20 000 triangles (8 au maximum en tout), un maillage fige seulement pour les siens. On en fabrique donc un seul
-- a la fois, puis on garde sa copie figee, detruite en meme temps que l'objet.
local building = false
local function freeze(mesh)
    local ok, fixed = pcall(AssetService.CreateEditableMeshAsync, AssetService, Content.fromObject(mesh), { FixedSize = true })
    if ok and fixed then
        mesh:Destroy()
        return fixed
    end
    return mesh
end

-- Maillage lisse. Roblox peut refuser (reglage du jeu, memoire) : renvoie nil et la raison.
local function meshPart(piece, scale)
    while building do
        task.wait()
    end
    building = true
    local mesh
    local ok, result, offset = pcall(function()
        local low, high = piece.verts[1], piece.verts[1]
        for _, v in piece.verts do
            low, high = low:Min(v), high:Max(v)
        end
        local center = (low + high) / 2
        mesh = AssetService:CreateEditableMesh()
        assert(mesh, "memoire insuffisante")
        local vertexIds, normalIds, colorIds = {}, {}, {}
        for i, v in piece.verts do
            vertexIds[i] = mesh:AddVertex((v - center) * scale)
            normalIds[i] = mesh:AddNormal(piece.normals[i])
            colorIds[i] = mesh:AddColor(piece.colors[i], 1)
        end
        for i, t in piece.tris do
            if i % 3000 == 0 then
                task.wait() -- ne bloque pas le jeu
            end
            local a, b, c = t[1], t[2], t[3]
            local face = mesh:AddTriangle(vertexIds[a], vertexIds[b], vertexIds[c])
            mesh:SetFaceNormals(face, { normalIds[a], normalIds[b], normalIds[c] })
            mesh:SetFaceColors(face, { colorIds[a], colorIds[b], colorIds[c] })
        end
        mesh = freeze(mesh)
        local p = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
        local kept = mesh
        p.Destroying:Once(function()
            kept:Destroy()
        end)
        p.Color = Color3.new(1, 1, 1)
        p.Material = piece.material
        return p, CFrame.new(center * scale)
    end)
    building = false
    if ok then
        return result, offset
    end
    if mesh then
        mesh:Destroy()
    end
    return nil, result
end

Human.meshPart = meshPart

-- Raccourcit un morceau (enfant) : k = longueur par rapport a un adulte
local function shorten(piece, k)
    for i, v in piece.verts do
        piece.verts[i] = Vector3.new(v.X, v.Y * k, v.Z)
        local n = piece.normals[i]
        piece.normals[i] = Vector3.new(n.X, n.Y / k, n.Z).Unit
    end
    for _, b in piece.blobs do
        b.size = Vector3.new(b.size.X, b.size.Y * k, b.size.Z)
        b.cf = b.cf.Rotation + Vector3.new(b.cf.X, b.cf.Y * k, b.cf.Z)
    end
end

local ADULT = { spine = 1, arm = 1, fore = 1, thigh = 1, shin = 1 }

-- look : voir Body.build
function Human.new(look, parent)
    local self = setmetatable({}, Human)
    self.folder = Instance.new("Folder")
    self.folder.Name = "Humain"
    self.folder.Parent = parent
    self.items = {} -- { part, bone, offset }
    self.pose, self.bones = {}, {}
    self.girth = (look.girth or 1) * (look.shoulders or 1)
    self.sole = 0.31
    self.scale = look.scale or 1
    self.long = look.long or ADULT
    self.body, self.cape = {}, {}
    self.version = { body = 0, cape = 0 }
    self.bands, self.wind, self.gust = table.create(Body.CAPE_BANDS, 0.15), 0, 0
    self.bandSpeed, self.sides, self.sideSpeed = table.create(Body.CAPE_BANDS, 0), table.create(Body.CAPE_BANDS, 0), table.create(Body.CAPE_BANDS, 0)
    self.slide = 0
    self:setLook(look)
    return self
end

function Human:clear(slot)
    for _, item in self[slot] do
        item.part:Destroy()
    end
    self[slot] = {}
    self.items = table.clone(self.body)
    table.move(self.cape, 1, #self.cape, #self.items + 1, self.items)
end

-- Construit des morceaux en arriere-plan, puis remplace les anciens d'un coup.
-- slot : "body" ou "cape"
function Human:swap(slot, makePieces, scaleOf, after)
    self.version[slot] += 1
    local version = self.version[slot]
    task.spawn(function()
        local list = {}
        local function add(p, bone, offset)
            prepare(p)
            table.insert(list, { part = p, bone = bone, offset = offset })
        end
        local useMesh = true
        for _, piece in makePieces() do
            if self.version[slot] ~= version then -- une autre tenue a ete choisie : celle-ci ne sert plus
                break
            end
            local size = scaleOf(piece)
            local long = self.long[(piece.bone:gsub("[LR]$", ""))]
            if long and long ~= 1 then
                shorten(piece, long)
            end
            local p, offset
            if useMesh then
                p, offset = meshPart(piece, size)
                if not p and self.version[slot] == version and #self[slot] > 0 then -- plus de place : on enleve d'abord l'ancienne tenue
                    self:clear(slot)
                    p, offset = meshPart(piece, size)
                end
                if not p then
                    useMesh = false
                    warn("[CoinRunner] Corps simplifie, maillages refuses : " .. tostring(offset))
                end
            end
            if p then
                add(p, piece.bone, offset)
            else
                for _, blob in piece.blobs do
                    local b = Instance.new("Part")
                    b.Color, b.Material = blob.color, piece.material
                    local s, cf = blob.size * size, blob.cf.Rotation + blob.cf.Position * size
                    if blob.tube then -- un cylindre est couche sur X : on le redresse
                        s, cf = Vector3.new(s.Y, s.X, s.Z), cf * CFrame.Angles(0, 0, math.pi / 2)
                    end
                    b.Size = s
                    if not blob.box then
                        local round = Instance.new("SpecialMesh")
                        round.MeshType = if blob.tube then Enum.MeshType.Cylinder else Enum.MeshType.Sphere
                        round.Parent = b
                    end
                    add(b, piece.bone, cf)
                end
            end
            task.wait() -- etale le travail sur plusieurs images
        end
        if after then
            after(add)
        end
        if version ~= self.version[slot] then -- une autre tenue a ete choisie entre-temps
            for _, item in list do
                item.part:Destroy()
            end
            return
        end
        self:clear(slot)
        self[slot] = list
        self.items = table.clone(self.body)
        table.move(self.cape, 1, #self.cape, #self.items + 1, self.items)
        for _, item in list do
            item.part.Parent = self.folder
        end
        if slot == "body" then
            self.ready = true
        end
    end)
end

-- Change de tenue (meme taille et meme corpulence)
function Human:setLook(look)
    local headScale = self.scale * (look.headSize or 1)
    self:swap("body", function()
        return Body.build(look)
    end, function(piece)
        return if piece.bone == "head" then headScale else self.scale
    end, function(add)
        -- yeux
        if look.cartoon then
            return -- deja dans le visage (voir Body.buildFace)
        end
        for side = -1, 1, 2 do
            for _, eye in {
                { 0.09, -0.262, Color3.fromRGB(232, 228, 222) },
                { 0.045, -0.293, look.eyes },
                { 0.022, -0.3065, Color3.fromRGB(10, 10, 12) },
            } do
                local b = Instance.new("Part")
                b.Shape = Enum.PartType.Ball
                b.Size = Vector3.one * eye[1] * headScale
                b.Color, b.Material, b.Reflectance = eye[3], Enum.Material.SmoothPlastic, 0.08
                b.CastShadow = false
                add(b, "head", CFrame.new(Vector3.new(side * 0.108, 0.032, eye[2]) * headScale))
            end
        end
    end)
end

-- Met une cape (voir Looks.capes), ou l'enleve avec nil
function Human:setCape(style)
    self:swap("cape", function()
        return if style then Body.buildCape(style) else {}
    end, function()
        return self.scale
    end)
end

-- Fait vivre la cape. speed : vent de face (0 a 1) ; rise : vitesse verticale ;
-- x : position sur la largeur, pour qu'elle traine quand on change de voie.
-- Chaque bande est un ressort : elle part en retard, depasse, puis se calme.
function Human:updateCape(dt, speed, rise, x)
    dt = math.clamp(dt, 0.001, 0.05)
    self.wind += (speed - self.wind) * (1 - math.exp(-dt * 5))
    self.gust = math.max(0, self.gust - dt * 0.9)
    local wind = math.min(1, self.wind + self.gust * 0.7)
    self.capeTime = (self.capeTime or 0) + dt * (2.4 + 9 * wind)
    local slide = math.clamp((x - (self.lastX or x)) / dt, -60, 60)
    self.lastX = x
    self.slide += (slide - self.slide) * (1 - math.exp(-dt * 18))
    local time, pull = self.capeTime, math.abs(self.slide) / 60
    -- elle s'ouvre en grand quand on retombe, se plaque quand on monte
    local lift = math.clamp(-rise * 0.026, -0.35, 0.7)
    local n = #self.bands
    for i = 1, n do
        local f = i / n
        -- des vagues qui descendent le tissu, et un claquement au bout
        local wave = (0.05 + 0.24 * wind) * f * (math.sin(time - f * 5.5) + 0.35 * math.sin(time * 1.9 - f * 10))
        local drift = (0.05 + 0.1 * wind) * (0.3 + 0.7 * f) * math.sin(time * 0.55 - f * 3)
        local target = (0.1 + 0.85 * wind + lift + 0.35 * pull) * (0.6 + 0.45 * f) + wave
        local side = -self.slide * 0.017 * (0.35 + 0.65 * f) + drift
        local k = 190 - 110 * f -- le bas suit en retard
        local damp = 0.9 * math.sqrt(k)
        self.bandSpeed[i] += ((target - self.bands[i]) * k - self.bandSpeed[i] * damp) * dt
        self.sideSpeed[i] += ((side - self.sides[i]) * k - self.sideSpeed[i] * damp * 0.7) * dt
        self.bands[i] += self.bandSpeed[i] * dt
        self.sides[i] += self.sideSpeed[i] * dt
    end
end

-- ===== Poses =====
-- jambes : hip (+ = vers l'avant), knee, ankle ; bras : arm (+ = vers l'avant), out, elbow
local REST = {
    pitch = 0, yaw = 0, roll = 0, spine = 0, twist = 0, bend = 0, nod = 0, look = 0, up = 0,
    hipL = 0, kneeL = 0.05, ankleL = 0, hipR = 0, kneeR = 0.05, ankleR = 0, apart = 0.06,
    armL = 0.05, outL = 0.14, elbowL = 0.25, armR = 0.05, outR = 0.14, elbowR = 0.25,
}

local function with(values)
    return setmetatable(values, { __index = REST })
end

local POSES = {}

function POSES.idle(t)
    local sway = math.sin(t * 2.6)
    local beat = 0.5 + 0.5 * math.sin(t * 5.2)
    return with({
        up = 0, bend = 0.035 * sway, roll = 0.03 * sway, yaw = 0.05 * sway, spine = -0.02 + 0.025 * beat, nod = 0.05 + 0.09 * beat, look = 0.3 * math.sin(t * 0.55), twist = 0.07 * sway,
        hipL = 0.05 + 0.09 * beat, kneeL = 0.1 + 0.18 * beat, ankleL = 0.05 + 0.09 * beat, hipR = 0.12 + 0.09 * beat, kneeR = 0.24 + 0.18 * beat, ankleR = 0.12 + 0.09 * beat, apart = 0.12,
        armL = 0.05 + 0.1 * sway, armR = 0.05 - 0.1 * sway, outL = 0.2 + 0.05 * beat, outR = 0.2 + 0.05 * beat, elbowL = 0.4 + 0.12 * beat, elbowR = 0.4 + 0.12 * beat,
    })
end

-- accueil : bien campe sur ses jambes, le regard qui balaie
function POSES.cool(t)
    local beat, look = 0.5 + 0.5 * math.sin(t * 2.2), math.sin(t * 0.6)
    return with({
        yaw = 0.2, roll = -0.03, spine = -0.04 - 0.02 * beat, bend = 0.05, nod = 0.03 + 0.05 * beat, look = -0.1 + 0.2 * look, twist = -0.1,
        hipL = -0.05, kneeL = 0.05, ankleL = 0.05, hipR = 0.3, kneeR = 0.42, ankleR = 0.12, apart = 0.19,
        armL = -0.1, outL = 0.34 + 0.03 * beat, elbowL = 0.55, armR = 0.12, outR = 0.36 + 0.03 * beat, elbowR = 0.7,
    })
end

-- phase : position dans la foulee ; power 0..1 selon la vitesse
-- Foulee legere : sur la pointe des pieds, corps en l'air quand les jambes sont ouvertes
function POSES.run(phase, power)
    local function leg(p)
        local s = math.sin(p)
        return 0.36 + (0.76 + 0.2 * power) * s, 0.2 + (1.6 + 0.3 * power) * math.max(0, math.cos(p)) ^ 1.25, -0.3 + 0.28 * math.max(0, -s)
    end
    local hipL, kneeL, ankleL = leg(phase)
    local hipR, kneeR, ankleR = leg(phase + math.pi)
    local s, c = math.sin(phase), math.cos(phase)
    return with({
        pitch = -0.09 - 0.09 * power, spine = -0.1, twist = -0.32 * s, yaw = 0.16 * s, roll = 0.045 * c, bend = -0.07 * c,
        nod = 0.15, look = 0.16 * s, up = 0.05 + (0.34 + 0.1 * power) * s * s,
        hipL = hipL, kneeL = kneeL, ankleL = ankleL, hipR = hipR, kneeR = kneeR, ankleR = ankleR,
        armL = -0.12 - 0.95 * s, armR = -0.12 + 0.95 * s, outL = 0.2 + 0.08 * c, outR = 0.2 - 0.08 * c,
        elbowL = 1.4 - 0.5 * s, elbowR = 1.4 + 0.5 * s,
    })
end

POSES.heroL = with({ pitch = -0.06, roll = -0.24, spine = 0.06, nod = 0.12, hipL = -0.25, kneeL = 0.45, ankleL = -0.6, hipR = 1.25, kneeR = 1.55, ankleR = -0.4, apart = 0.16, armL = 0.25, outL = 2.75, elbowL = 0.25, armR = -0.2, outR = 0.75, elbowR = 0.35 }) -- poing gauche leve, un genou monte, corps penche
POSES.heroR = with({ pitch = -0.06, roll = 0.24, spine = 0.06, nod = 0.12, hipR = -0.25, kneeR = 0.45, ankleR = -0.6, hipL = 1.25, kneeL = 1.55, ankleL = -0.4, apart = 0.16, armR = 0.25, outR = 2.75, elbowR = 0.25, armL = -0.2, outL = 0.75, elbowL = 0.35 }) -- le meme, de l'autre cote
POSES.wheel = with({ spine = 0.04, hipL = 0.1, kneeL = 0.12, ankleL = -0.5, hipR = 0.1, kneeR = 0.12, ankleR = -0.5, apart = 0.62, armL = 0.1, outL = 1.85, elbowL = 0.1, armR = 0.1, outR = 1.85, elbowR = 0.1 }) -- roue : bras et jambes en etoile
POSES.star = with({ pitch = -0.12, spine = -0.05, nod = 0.1, hipL = 0.75, kneeL = 0.95, ankleL = -0.35, hipR = 0.2, kneeR = 0.4, ankleR = -0.45, apart = 0.3, armL = 0.2, outL = 1.75, elbowL = 0.3, armR = 0.2, outR = 1.75, elbowR = 0.3 }) -- fin de saut : bras grands ouverts
POSES.ball = with({ pitch = -0.3, spine = -1.05, nod = -0.75, hipL = 2.15, kneeL = 2.35, ankleL = 0.1, hipR = 2.05, kneeR = 2.3, ankleR = 0.1, apart = 0.1, armL = 1.5, outL = 0.12, elbowL = 1.2, armR = 1.5, outR = 0.12, elbowR = 1.2 }) -- roulade : corps en boule
POSES.flip = with({ pitch = -0.1, spine = -0.6, nod = -0.4, hipL = 1.95, kneeL = 2.1, ankleL = -0.3, hipR = 1.8, kneeR = 2.15, ankleR = -0.3, apart = 0.12, armL = 1.15, elbowL = 0.9, outL = 0.15, armR = 1.15, elbowR = 0.9, outR = 0.15 })
POSES.down = with({ pitch = 1.5, spine = 0.05, hipL = 0.35, kneeL = 0.7, hipR = 0.02, kneeR = 0.15, apart = 0.2, armL = 0.3, outL = 1.15, elbowL = 0.5, armR = 0.2, outR = 1.3, elbowR = 0.4, look = 0.4 })
Human.POSES = POSES

-- Se rapproche de la pose voulue ; add : petits angles en plus
function Human:blend(target, dt, rate, add)
    local k = 1 - math.exp(-dt * rate)
    for name, rest in REST do
        local now = self.pose[name] or rest
        self.pose[name] = now + (target[name] + (add and add[name] or 0) - now) * k
    end
end

-- base : point au sol sous le personnage. float : 0 = pieds poses, 1 = bassin libre (saut)
function Human:place(base, fixedHeight, float)
    local p, b, g, long = self.pose, {}, self.girth, self.long
    if not p.pitch then
        return
    end
    local function solve(height)
        b.root = CFrame.new(0, height, 0) * CFrame.Angles(0, p.yaw, 0) * CFrame.Angles(p.pitch, 0, p.roll)
        for side, s in { L = -1, R = 1 } do
            b["thigh" .. side] = b.root * CFrame.new(s * 0.35 * g, -0.12, 0) * CFrame.Angles(0, 0, s * p.apart) * CFrame.Angles(p["hip" .. side], 0, 0)
            b["shin" .. side] = b["thigh" .. side] * CFrame.new(0, -1.36 * long.thigh, 0) * CFrame.Angles(-p["knee" .. side], 0, 0)
            b["foot" .. side] = b["shin" .. side] * CFrame.new(0, -1.25 * long.shin, 0) * CFrame.Angles(p["ankle" .. side], 0, -s * p.apart)
        end
    end
    solve(0)
    local height = fixedHeight
    if not height then
        local lowest = math.huge
        for _, side in { "L", "R" } do
            for _, z in { 0.28, -0.6 } do
                lowest = math.min(lowest, (b["foot" .. side] * Vector3.new(0, -0.31, z)).Y)
            end
        end
        height = p.up - lowest
        height += (0.14 + 1.36 * long.thigh + 1.25 * long.shin - height) * (float or 0)
    end
    solve(height)
    b.spine = b.root * CFrame.new(0, 0.28, 0) * CFrame.Angles(p.spine, p.twist, p.bend)
    b.head = b.spine * CFrame.new(0, 1.9, -0.02) * CFrame.Angles(p.nod, p.look, 0)
    for side, s in { L = -1, R = 1 } do
        b["arm" .. side] = b.spine * CFrame.new(s * 0.66 * g, 1.27 * long.spine, 0.02) * CFrame.Angles(0, 0, s * p["out" .. side]) * CFrame.Angles(p["arm" .. side], 0, 0)
        b["fore" .. side] = b["arm" .. side] * CFrame.new(0, -0.98 * long.arm, 0) * CFrame.Angles(p["elbow" .. side], 0, 0)
        b["hand" .. side] = b["fore" .. side] * CFrame.new(0, -0.95 * long.fore, 0)
    end
    if #self.cape > 0 then
        -- la cape pend des epaules, contre le dos au moins, et jamais sous le sol
        local band = Body.CAPE_LENGTH / #self.bands
        local at = (b.spine * CFrame.new(0, 1.42 * long.spine, 0.6)).Position
        local back = -(p.pitch + p.spine) + 0.04
        local facing = (p.yaw + p.twist) * (1 - 0.75 * math.min(1, self.wind)) -- le vent la ramene dans l'axe
        for i, angle in self.bands do
            local f, side = i / #self.bands, self.sides[i]
            angle = math.max(angle, back * (1 - 0.4 * f))
            local room = (at.Y - 0.1) / band
            if room < 1 then
                angle = math.max(angle, math.acos(math.clamp(room, -0.5, 1)))
            end
            b["cape" .. i] = CFrame.new(at) * CFrame.Angles(0, facing + side * 0.8, 0) * CFrame.Angles(0, 0, side * 0.6) * CFrame.Angles(-angle, 0, 0)
            at = (b["cape" .. i] * CFrame.new(0, -band, 0)).Position
        end
    end
    -- le squelette est calcule a taille adulte, puis reduit
    for name, cf in b do
        self.bones[name] = base * (cf.Rotation + cf.Position * self.scale)
    end
    local parts, frames = {}, {}
    for i, item in self.items do
        parts[i], frames[i] = item.part, self.bones[item.bone] * item.offset
    end
    workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Squelette au repos, sans rien creer dans le monde (images de la boutique)
function Human.still(look, cape)
    local still = setmetatable({
        items = {}, bones = {}, pose = POSES.idle(0), scale = 1, wind = 0,
        girth = (look.girth or 1) * (look.shoulders or 1), long = look.long or ADULT,
        cape = if cape then { true } else {}, bands = table.create(Body.CAPE_BANDS, 0.42), sides = table.create(Body.CAPE_BANDS, 0),
    }, Human)
    still:place(CFrame.new())
    return still.bones
end

return Human
