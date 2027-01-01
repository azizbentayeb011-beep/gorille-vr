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
    local breath = math.sin(t * 1.8)
    return with({ spine = 0.02 * breath, hipR = 0.06, kneeR = 0.14, ankleR = 0.06, apart = 0.11, twist = 0.05, look = 0.25 * math.sin(t * 0.5), outL = 0.16 + 0.02 * breath, outR = 0.16 + 0.02 * breath, armL = 0.02, armR = 0.08 })
end

-- phase : position dans la foulee ; power 0..1 selon la vitesse
function POSES.run(phase, power)
    local function leg(p)
        local swing = math.max(0, math.cos(p))
        return 0.28 + (0.72 + 0.2 * power) * math.sin(p), 0.28 + (1.45 + 0.3 * power) * swing ^ 1.3, -0.15 + 0.45 * math.max(0, -math.sin(p))
    end
    local hipL, kneeL, ankleL = leg(phase)
    local hipR, kneeR, ankleR = leg(phase + math.pi)
    local s = math.sin(phase)
    return with({
        pitch = -0.1 - 0.06 * power, spine = -0.14, twist = -0.2 * s, yaw = 0.1 * s, nod = 0.2, look = 0.1 * s,
        up = 0.16 * math.abs(math.cos(phase)) ^ 2,
        hipL = hipL, kneeL = kneeL, ankleL = ankleL, hipR = hipR, kneeR = kneeR, ankleR = ankleR,
        armL = -0.1 - 0.85 * s, armR = -0.1 + 0.85 * s, outL = 0.16, outR = 0.16,
        elbowL = 1.5 - 0.3 * s, elbowR = 1.5 + 0.3 * s,
    })
end

POSES.jump = with({ pitch = -0.12, spine = -0.1, hipL = 1.25, kneeL = 1.5, ankleL = -0.3, hipR = -0.25, kneeR = 0.75, ankleR = -0.5, armL = -0.7, elbowL = 1, outL = 0.5, armR = 1.5, elbowR = 1.1, outR = 0.35 })
POSES.fall = with({ pitch = -0.08, hipL = 0.7, kneeL = 0.95, hipR = 0.15, kneeR = 0.6, ankleR = -0.3, armL = 0.4, outL = 1.1, elbowL = 0.6, armR = 0.4, outR = 1.1, elbowR = 0.6 })
POSES.slide = with({ pitch = 1.12, spine = -0.3, nod = -0.45, hipL = 0.12, kneeL = 0.1, ankleL = 0.1, hipR = 0.75, kneeR = 1.35, armL = -0.75, outL = 0.5, elbowL = 0.3, armR = 0.7, outR = 0.3, elbowR = 0.7 })
POSES.skate = with({ yaw = -1.15, pitch = -0.12, spine = -0.22, hipL = 0.75, kneeL = 1.05, ankleL = 0.3, hipR = 0.75, kneeR = 1.05, ankleR = 0.3, apart = 0.42, look = 0.9, armL = 0.3, outL = 0.95, elbowL = 0.45, armR = 0.25, outR = 0.85, elbowR = 0.6 })
POSES.crouch = with({ yaw = -1.15, pitch = -0.35, spine = -0.75, nod = 0.5, hipL = 1.75, kneeL = 2.25, ankleL = 0.45, hipR = 1.75, kneeR = 2.25, ankleR = 0.45, apart = 0.4, look = 0.9, armL = 0.9, outL = 0.8, elbowL = 0.5, armR = 0.1, outR = 0.9, elbowR = 0.5 })
POSES.fly = with({ pitch = -0.85, spine = 0.18, nod = 0.55, hipL = -0.1, kneeL = 0.35, ankleL = -0.6, hipR = 0.15, kneeR = 0.6, ankleR = -0.6, armL = -0.35, outL = 0.5, elbowL = 0.3, armR = -0.35, outR = 0.5, elbowR = 0.3 })
POSES.down = with({ pitch = 1.5, spine = 0.05, hipL = 0.35, kneeL = 0.7, hipR = 0.02, kneeR = 0.15, apart = 0.2, armL = 0.3, outL = 1.15, elbowL = 0.5, armR = 0.2, outR = 1.3, elbowR = 0.4, look = 0.4 })
Human.POSES = POSES

-- Se rapproche de la pose voulue
function Human:blend(target, dt, rate)
    local k = 1 - math.exp(-dt * rate)
    for name, rest in REST do
        local now = self.pose[name] or rest
        self.pose[name] = now + (target[name] - now) * k
    end
end

-- base : point au sol sous le personnage. grounded : pose les pieds au sol.
function Human:place(base, fixedHeight)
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
