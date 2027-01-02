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

-- Maillage lisse. Roblox peut refuser (reglage du jeu, memoire) : renvoie nil.
local function meshPart(piece, scale)
    local ok, result, offset = pcall(function()
        local low, high = piece.verts[1], piece.verts[1]
        for _, v in piece.verts do
            low, high = low:Min(v), high:Max(v)
        end
        local center = (low + high) / 2
        local mesh = AssetService:CreateEditableMesh()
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
        local p = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
        p.Color = Color3.new(1, 1, 1)
        p.Material = piece.material
        return p, CFrame.new(center * scale)
    end)
    if ok then
        return result, offset
    end
    return nil, result
end

Human.meshPart = meshPart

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
    local scale, headScale = self.scale, (look.scale or 1) * (look.headSize or 1)

    local function add(p, bone, offset)
        prepare(p)
        p.Parent = self.folder
        table.insert(self.items, { part = p, bone = bone, offset = offset })
    end
    task.spawn(function()
        local useMesh = true
        for _, piece in Body.build(look) do
            local size = if piece.bone == "head" then headScale else scale
            local p, offset
            if useMesh then
                p, offset = meshPart(piece, size)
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
                    b.Size, b.Color, b.Material = blob.size * size, blob.color, piece.material
                    local round = Instance.new("SpecialMesh")
                    round.MeshType = Enum.MeshType.Sphere
                    round.Parent = b
                    add(b, piece.bone, blob.cf.Rotation + blob.cf.Position * size)
                end
            end
            task.wait() -- etale le travail sur plusieurs images
        end
        self.ready = true
        -- yeux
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
    return self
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

function POSES.skate(t)
    local sway = math.sin(t * 3.2)
    return with({
        yaw = -1.15, pitch = -0.1, spine = -0.2 + 0.04 * sway, bend = 0.07 * sway, look = 0.9, apart = 0.42,
        hipL = 0.72 + 0.1 * sway, kneeL = 1 + 0.18 * sway, ankleL = 0.3 + 0.08 * sway, hipR = 0.72 + 0.1 * sway, kneeR = 1 + 0.18 * sway, ankleR = 0.3 + 0.08 * sway,
        armL = 0.25, outL = 1.05 + 0.16 * sway, elbowL = 0.4, armR = 0.2, outR = 0.95 - 0.16 * sway, elbowR = 0.5,
    })
end

function POSES.fly(t)
    local sway = math.sin(t * 2.4)
    local kick = math.sin(t * 7)
    return with({
        pitch = -0.85 + 0.05 * sway, roll = 0.06 * sway, spine = 0.2, nod = 0.55, hipL = 0.02 + 0.22 * kick, kneeL = 0.4 - 0.2 * kick, ankleL = -0.6, hipR = 0.02 - 0.22 * kick, kneeR = 0.4 + 0.2 * kick, ankleR = -0.6,
        armL = -0.4, outL = 0.75 + 0.12 * sway, elbowL = 0.25, armR = -0.4, outR = 0.75 - 0.12 * sway, elbowR = 0.25,
    })
end

POSES.grab = with({ pitch = -0.05, yaw = -0.35, spine = -0.3, nod = 0.1, hipL = 1.75, kneeL = 1.9, ankleL = -0.3, hipR = 0.55, kneeR = 1.5, ankleR = -0.5, apart = 0.2, armL = 0.75, elbowL = 0.25, outL = 0.25, armR = 0.4, elbowR = 0.35, outR = 2.1 })
POSES.spin = with({ pitch = -0.04, spine = -0.06, hipL = 0.9, kneeL = 1.5, ankleL = -0.5, hipR = -0.1, kneeR = 0.45, ankleR = -0.6, armL = 0.9, elbowL = 1.7, outL = 0.25, armR = 0.7, elbowR = 1.7, outR = 0.25, look = 0.3 })
POSES.flip = with({ pitch = -0.1, spine = -0.6, nod = -0.4, hipL = 1.95, kneeL = 2.1, ankleL = -0.3, hipR = 1.8, kneeR = 2.15, ankleR = -0.3, apart = 0.12, armL = 1.15, elbowL = 0.9, outL = 0.15, armR = 1.15, elbowR = 0.9, outR = 0.15 })
POSES.fall = with({ pitch = -0.1, spine = -0.06, hipL = 0.75, kneeL = 0.85, ankleL = -0.35, hipR = 0.05, kneeR = 0.45, ankleR = -0.45, apart = 0.12, armL = 0.35, outL = 1.35, elbowL = 0.4, armR = 0.15, outR = 1.35, elbowR = 0.4 })
POSES.slide = with({ pitch = 1.1, yaw = -0.3, roll = 0.12, spine = -0.35, nod = -0.5, look = 0.25, hipL = 0.5, kneeL = 0.08, ankleL = 0.1, hipR = 1.25, kneeR = 1.75, armL = -0.8, outL = 0.45, elbowL = 0.25, armR = 0.9, outR = 1.3, elbowR = 0.5 })
POSES.ollie = with({ yaw = -1.15, pitch = -0.1, spine = -0.35, nod = 0.15, hipL = 1.5, kneeL = 1.85, ankleL = 0.35, hipR = 1.35, kneeR = 1.8, ankleR = 0.35, apart = 0.34, look = 0.9, armL = 0.2, outL = 1.5, elbowL = 0.35, armR = 0.1, outR = 1.35, elbowR = 0.45 })
POSES.crouch = with({ yaw = -1.15, pitch = -0.35, spine = -0.75, nod = 0.5, hipL = 1.75, kneeL = 2.25, ankleL = 0.45, hipR = 1.75, kneeR = 2.25, ankleR = 0.45, apart = 0.4, look = 0.9, armL = 0.9, outL = 0.8, elbowL = 0.5, armR = 0.1, outR = 0.9, elbowR = 0.5 })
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
    local p, b, g = self.pose, {}, self.girth
    if not p.pitch then
        return
    end
    local function solve(height)
        b.root = CFrame.new(0, height, 0) * CFrame.Angles(0, p.yaw, 0) * CFrame.Angles(p.pitch, 0, p.roll)
        for side, s in { L = -1, R = 1 } do
            b["thigh" .. side] = b.root * CFrame.new(s * 0.27 * g, -0.12, 0) * CFrame.Angles(0, 0, s * p.apart) * CFrame.Angles(p["hip" .. side], 0, 0)
            b["shin" .. side] = b["thigh" .. side] * CFrame.new(0, -1.36, 0) * CFrame.Angles(-p["knee" .. side], 0, 0)
            b["foot" .. side] = b["shin" .. side] * CFrame.new(0, -1.25, 0) * CFrame.Angles(p["ankle" .. side], 0, -s * p.apart)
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
        height += (2.75 - height) * (float or 0)
    end
    solve(height)
    b.spine = b.root * CFrame.new(0, 0.28, 0) * CFrame.Angles(p.spine, p.twist, p.bend)
    b.head = b.spine * CFrame.new(0, 2.08, -0.02) * CFrame.Angles(p.nod, p.look, 0)
    for side, s in { L = -1, R = 1 } do
        b["arm" .. side] = b.spine * CFrame.new(s * 0.66 * g, 1.27, 0.02) * CFrame.Angles(0, 0, s * p["out" .. side]) * CFrame.Angles(p["arm" .. side], 0, 0)
        b["fore" .. side] = b["arm" .. side] * CFrame.new(0, -0.98, 0) * CFrame.Angles(p["elbow" .. side], 0, 0)
        b["hand" .. side] = b["fore" .. side] * CFrame.new(0, -0.95, 0)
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

function Human:setFaded(faded)
    if faded ~= self.faded then
        self.faded = faded
        for _, item in self.items do
            item.part.LocalTransparencyModifier = if faded then 0.6 else 0
        end
    end
end

return Human
