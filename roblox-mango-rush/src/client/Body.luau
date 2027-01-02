--[[
    COIN RUNNER - forme du corps humain
    Calcule les maillages (sommets, normales, couleurs, triangles) de chaque
    morceau du corps. Aucun objet n'est cree ici, voir Human.
    Unites : studs. Avant = -Z, droite = +X. Chaque morceau part de son articulation.
]]
local Body = {}

local V, C = Vector3.new, Color3.fromRGB
local TAU = math.pi * 2

-- reglages du personnage en cours de construction (voir Body.build)
local girth, young, cartoon = 1, false, false

local function smooth(a, b, x)
    local t = math.clamp((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
end

local function bump(x, y, sx, sy)
    return math.exp(-(x * x) / (sx * sx) - (y * y) / (sy * sy))
end

local function shade(color, k)
    return Color3.new(math.clamp(color.R * k, 0, 1), math.clamp(color.G * k, 0, 1), math.clamp(color.B * k, 0, 1))
end

local function newMesh(name, bone, material)
    return { name = name, bone = bone, material = material, verts = {}, colors = {}, tris = {}, blobs = {} }
end

-- Relie une grille de "rows" anneaux de "seg" sommets
local function stitch(mesh, first, rows, seg)
    for r = 0, rows - 2 do
        for s = 0, seg - 1 do
            local a = first + r * seg + s
            local b = first + r * seg + (s + 1) % seg
            table.insert(mesh.tris, { a, b, b + seg })
            table.insert(mesh.tris, { a, b + seg, a + seg })
        end
    end
end

-- Volume arrondi passant par des anneaux { y, rx, rz, cx, cz }, de haut en bas
-- opts : seg, sub, square, folds (plis du tissu), color(t, angle, p), cf
local function loft(mesh, rings, opts)
    local seg, sub = opts.seg or 24, opts.sub or 5
    local cf = opts.cf or CFrame.new()
    local folds, power = opts.folds or 0, opts.square or 1
    local list = {}
    local n = #rings
    local function get(i, k)
        return rings[math.clamp(i, 1, n)][k] or 0
    end
    for i = 1, n - 1 do
        for j = 0, if i == n - 1 then sub else sub - 1 do
            local t = j / sub
            local ring = {}
            local wide = (if opts.fixed then 1 else girth) * (opts.wide or 1)
            for k = 1, 5 do
                local a, b, c, d = get(i - 1, k), get(i, k), get(i + 1, k), get(i + 2, k)
                ring[k] = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
                if k > 1 then
                    ring[k] *= wide
                end
            end
            table.insert(list, ring)
        end
    end
    -- bouts arrondis
    local function cap(ring, dir)
        local r = math.min(ring[2], ring[3])
        return {
            { ring[1] + dir * r * 0.34, ring[2] * 0.72, ring[3] * 0.72, ring[4], ring[5] },
            { ring[1] + dir * r * 0.46, ring[2] * 0.02, ring[3] * 0.02, ring[4], ring[5] },
        }
    end
    local top, bottom = cap(list[1], if opts.flat then 0 else 1), cap(list[#list], if opts.flat then 0 else -1)
    table.insert(list, 1, top[1])
    table.insert(list, 1, top[2])
    table.insert(list, bottom[1])
    table.insert(list, bottom[2])

    local first = #mesh.verts + 1
    local seed = first * 0.37
    for i, ring in list do
        local t = (i - 1) / (#list - 1)
        for s = 0, seg - 1 do
            local a = s / seg * TAU
            local ca, sa = math.cos(a), math.sin(a)
            local fold = 0
            if folds > 0 then
                fold = math.noise(ca * 1.3 + seed, ring[1] * 5 + sa * 1.2, sa * 1.3) + 0.5 * math.noise(ca * 3, ring[1] * 11, sa * 3 + seed)
            end
            local k = 1 + fold * folds
            local x = math.sign(ca) * math.abs(ca) ^ power * ring[2] * k + ring[4]
            local z = math.sign(sa) * math.abs(sa) ^ power * ring[3] * k + ring[5]
            local p = V(x, ring[1], z)
            table.insert(mesh.verts, cf * p)
            table.insert(mesh.colors, shade(opts.color(t, a, p), 1 + fold * (if folds > 0 then 0.13 else 0)))
        end
    end
    stitch(mesh, first, #list, seg)

    -- version de secours : une pile d'ellipsoides
    for i = 1, n - 1 do
        for j = 0, if i == n - 1 then 2 else 1 do
            local t = j / 2
            local a, b = rings[i], rings[i + 1]
            local function mix(k)
                return (a[k] or 0) + ((b[k] or 0) - (a[k] or 0)) * t
            end
            local wide = (if opts.fixed then 1 else girth) * (opts.wide or 1)
            local p = V(mix(4) * wide, mix(1), mix(5) * wide)
            table.insert(mesh.blobs, {
                cf = cf * CFrame.new(p),
                size = V(mix(2) * 2 * wide, math.max(math.abs(a[1] - b[1]) * 1.5, math.min(mix(2), mix(3)) * 1.1), mix(3) * 2 * wide),
                color = opts.color((i - 1 + t) / (n - 1), -math.pi / 2, p + V(0.08, 0, 0)), -- a cote de la fermeture eclair
            })
        end
    end
end

local function computeNormals(mesh)
    local sums = table.create(#mesh.verts, Vector3.zero)
    for _, t in mesh.tris do
        local a, b, c = mesh.verts[t[1]], mesh.verts[t[2]], mesh.verts[t[3]]
        local normal = (b - a):Cross(c - a)
        for _, i in t do
            sums[i] += normal
        end
    end
    for i, sum in sums do
        sums[i] = if sum.Magnitude > 1e-9 then sum.Unit else Vector3.yAxis
    end
    mesh.normals = sums
end

-- Eclair centre en 0, environ 0.5 x 1 stud
local BOLT = { { 0.12, 0.5 }, { -0.25, -0.05 }, { -0.03, -0.05 }, { -0.14, -0.5 }, { 0.25, 0.1 }, { 0.03, 0.1 }, { 0.24, 0.5 } }

-- Applique un eclair net sur une surface : surface(x, y) donne le point 3D
local function addBolt(mesh, color, cx, cy, width, height, surface)
    local first, rows, columns = #mesh.verts + 1, 0, 5
    -- bord gauche et bord droit du dessin a la hauteur y
    for i = 0, 40 do
        local y = 0.4999 - i / 40 * 0.9998
        local left, right = math.huge, -math.huge
        for k = 1, #BOLT do
            local a, b = BOLT[k], BOLT[k % #BOLT + 1]
            if (a[2] > y) ~= (b[2] > y) then
                local x = a[1] + (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2])
                left, right = math.min(left, x), math.max(right, x)
            end
        end
        for c = 0, columns do
            local x = left + (right - left) * c / columns
            table.insert(mesh.verts, surface(cx + x * width, cy + y * height))
            table.insert(mesh.colors, color)
        end
        rows += 1
    end
    for r = 0, rows - 2 do
        for c = 0, columns - 1 do
            local p = first + r * (columns + 1) + c
            local q = p + columns + 1
            -- visible de l exterieur
            for _, t in { { p, q, p + 1 }, { p + 1, q, q + 1 } } do
                table.insert(mesh.tris, t)
            end
        end
    end
end

-- ===== Tete =====
local function headPoint(d)
    if cartoon then -- tete d'enfant : front haut, joues rondes, petit nez, petit menton
        local x, y, z = d.X * 0.325, d.Y * 0.375, d.Z * 0.345
        if y < 0 then
            local t = -y / 0.375
            x *= 1 + 0.06 * bump(t - 0.35, 0, 0.3, 1) - 0.24 * t ^ 3.2
            z *= if z < 0 then 1 - 0.06 * t else 1 - 0.36 * t
        else
            x *= 1 + 0.045 * math.sin(math.min(1, y / 0.375) * math.pi)
        end
        if d.Z < 0 then
            local ax, push = math.abs(x), 0
            push += 0.012 * bump(x, y - 0.17, 0.17, 0.09) -- front bombe
            push -= 0.03 * bump(ax - 0.118, y + 0.012, 0.07, 0.05) -- orbites
            push += 0.011 * math.exp(-(x / 0.034) ^ 2) * smooth(0.06, -0.08, y) * smooth(-0.14, -0.1, y) -- arete du nez
            push += 0.04 * bump(x, y + 0.108, 0.036, 0.027) -- bout du nez, rond
            push += 0.012 * bump(ax - 0.034, y + 0.116, 0.017, 0.016) -- narines
            push += 0.028 * bump(ax - 0.17, y + 0.14, 0.08, 0.075) -- joues
            push += 0.014 * bump(x, y + 0.19, 0.075, 0.03) -- bouche
            push -= 0.01 * bump(ax - 0.088, y + 0.18, 0.016, 0.02) -- coins du sourire
            push -= 0.01 * bump(x, y + 0.238, 0.05, 0.014)
            push += 0.02 * bump(x, y + 0.295, 0.06, 0.04) -- menton
            z -= push * smooth(0, 0.45, -d.Z)
        end
        return V(x, y, z)
    end
    local x, y, z = d.X * 0.285, d.Y * 0.385, d.Z * 0.345
    if y < 0 then -- machoire
        local t = -y / 0.385
        x *= 1 - (if young then 0.34 else 0.3) * t ^ 1.6
        z *= if z < 0 then 1 - 0.06 * t else 1 - 0.42 * t
    else
        x *= 1 + 0.05 * math.sin(math.min(1, y / 0.385) * math.pi)
    end
    if z > 0 then
        z *= 1.06
    end
    if d.Z < 0 then
        local front = smooth(0, 0.45, -d.Z)
        local ax = math.abs(x)
        local push = 0
        -- nez
        push += (if young then 0.07 else 0.088) * math.exp(-(x / 0.04) ^ 2) * smooth(0.09, -0.06, y) * smooth(-0.115, -0.075, y)
        push += 0.02 * bump(ax - 0.036, y + 0.075, 0.022, 0.025)
        -- arcade, orbites, pommettes
        push += (if young then 0.006 else 0.018) * bump(ax - 0.1, y - 0.098, 0.1, 0.03)
        push -= 0.045 * bump(ax - 0.108, y - 0.035, 0.058, 0.036)
        push += 0.014 * bump(ax - 0.165, y + 0.05, 0.06, 0.05)
        -- bouche et menton
        push += 0.012 * bump(x, y + 0.168, 0.095, 0.018)
        push += 0.014 * bump(x, y + 0.207, 0.075, 0.02)
        push -= 0.014 * bump(x, y + 0.187, 0.085, 0.007)
        push -= 0.014 * bump(x, y + 0.25, 0.07, 0.02)
        push += (if young then 0.02 else 0.032) * bump(x, y + 0.315, 0.08, 0.045)
        z -= push * front
    end
    return V(x, y, z)
end

local function sphereGrid(mesh, rows, seg, make)
    local first = #mesh.verts + 1
    for r = 0, rows - 1 do
        local lat = math.pi / 2 - math.pi * r / (rows - 1)
        for s = 0, seg - 1 do
            local u = s / seg * TAU
            -- plus de sommets devant (-Z) que derriere
            local a = -math.pi / 2 + u + 0.55 * math.sin(u) * -1
            local d = V(math.cos(lat) * math.cos(a), math.sin(lat), math.cos(lat) * math.sin(a))
            local p, color = make(d)
            table.insert(mesh.verts, p)
            table.insert(mesh.colors, color)
        end
    end
    stitch(mesh, first, rows, seg)
end

local function buildHead(look)
    local head = newMesh("Head", "head", Enum.Material.SmoothPlastic)
    local skin = look.skin
    sphereGrid(head, if cartoon then 84 else 56, if cartoon then 96 else 64, function(d)
        local p = headPoint(d)
        local color = skin
        if cartoon then
            if d.Z < 0 then
                local ax = math.abs(p.X)
                color = color:Lerp(C(222, 112, 96), 0.34 * bump(ax - 0.17, p.Y + 0.1, 0.07, 0.055)) -- joues
                color = color:Lerp(C(222, 112, 96), 0.25 * bump(p.X, p.Y + 0.11, 0.035, 0.03)) -- bout du nez
                color = color:Lerp(C(150, 84, 66), 0.16 * bump(ax - 0.122, p.Y + 0.012, 0.09, 0.06)) -- creux des yeux
                color = color:Lerp(C(96, 44, 36), 0.75 * bump(ax - 0.018, p.Y + 0.131, 0.01, 0.007)) -- narines
                -- quelques taches de rousseur
                local spot = math.noise(p.X * 42, p.Y * 42, 3)
                color = color:Lerp(C(150, 90, 62), 0.3 * smooth(0.3, 0.45, spot) * bump(ax - 0.1, p.Y + 0.085, 0.09, 0.03))
            end
            color = shade(color, 1 + 0.025 * math.noise(p.X * 9, p.Y * 9, p.Z * 9))
            if d.Z < 0 then -- la peau s'ouvre derriere les paupieres
                local e = ((math.abs(p.X) - 0.122) / 0.086) ^ 2 + ((p.Y + 0.014) / 0.06) ^ 2
                p += V(0, 0, 0.06 * smooth(1, 0.55, e))
            end
            return p, color
        end
        if d.Z < 0 then
            local ax = math.abs(p.X)
            local lips = math.max(bump(p.X, p.Y + 0.17, 0.085, 0.014), bump(p.X, p.Y + 0.204, 0.07, 0.015))
            color = color:Lerp(C(164, 92, 84), 0.75 * smooth(0.35, 0.8, lips))
            color = color:Lerp(C(90, 44, 40), 0.7 * bump(p.X, p.Y + 0.187, 0.075, 0.006))
            color = color:Lerp(C(200, 112, 92), 0.22 * bump(ax - 0.15, p.Y + 0.07, 0.07, 0.06))
            color = color:Lerp(C(120, 76, 62), 0.45 * bump(ax - 0.108, p.Y - 0.035, 0.07, 0.045))
            -- barbe naissante
            local beard = smooth(-0.1, -0.2, p.Y) * (1 - smooth(0.3, 0.7, lips))
            color = color:Lerp(look.hair, (if young then 0 else 0.16) * beard)
        end
        return p, shade(color, 1 + 0.05 * math.noise(p.X * 14, p.Y * 14, p.Z * 14))
    end)
    table.insert(head.blobs, { cf = CFrame.new(0, 0.05, 0.02), size = V(0.57, 0.66, 0.68), color = skin })
    table.insert(head.blobs, { cf = CFrame.new(0, -0.15, -0.08), size = V(0.44, 0.46, 0.5), color = skin })
    table.insert(head.blobs, { cf = CFrame.new(0, -0.03, -0.36), size = V(0.09, 0.17, 0.14), color = shade(skin, 0.95) })
    table.insert(head.blobs, { cf = CFrame.new(0, -0.19, -0.31), size = V(0.17, 0.06, 0.06), color = C(164, 92, 84) })
    for side = -1, 1, 2 do
        -- oreilles
        loft(head, { { 0.085, 0.02, 0.04 }, { 0.03, 0.03, 0.06 }, { -0.04, 0.026, 0.045 }, { -0.085, 0.018, 0.022 } }, {
            fixed = true, seg = 12, sub = 3, cf = CFrame.new(side * (if cartoon then 0.33 else 0.29), 0, 0.03) * CFrame.Angles(0.15, side * 0.35, 0),
            color = function(_, a)
                return shade(skin:Lerp(C(190, 96, 80), 0.25), if math.cos(a) * side > 0.3 then 0.85 else 1)
            end,
        })
        if cartoon then
            continue -- yeux et sourcils : voir buildFace
        end
        -- sourcils et paupieres
        loft(head, { { 0.062, 0.006, 0.006, 0, 0.022 }, { 0.02, 0.012, 0.01 }, { -0.05, 0.013, 0.01, 0, 0.004 } }, {
            fixed = true, seg = 8, sub = 4, cf = CFrame.new(side * 0.108, 0.1, -0.322) * CFrame.Angles(0, 0, -side * (math.pi / 2 - 0.12)),
            color = function()
                return look.hair
            end,
        })
        loft(head, { { 0.056, 0.006, 0.014, 0, 0.016 }, { 0, 0.021, 0.02 }, { -0.056, 0.006, 0.014, 0, 0.01 } }, {
            fixed = true, seg = 8, sub = 4, cf = CFrame.new(side * 0.108, 0.064, -0.302) * CFrame.Angles(0, 0, math.pi / 2),
            color = function()
                return shade(skin, 0.8)
            end,
        })
    end
    return head
end

-- Visage d'enfant : vrais yeux avec paupieres et cils, sourcils (la bouche est sous le masque)
local function buildFace(look)
    local face = newMesh("Face", "head", Enum.Material.SmoothPlastic)
    local DARK = C(26, 17, 16)
    local function grid(rows, seg, closed, make)
        local first = #face.verts + 1
        for r = 0, rows - 1 do
            for c = 0, seg - 1 do
                local p, color = make(r, c)
                table.insert(face.verts, p)
                table.insert(face.colors, color)
            end
        end
        for r = 0, rows - 2 do
            for c = 0, if closed then seg - 1 else seg - 2 do
                local a, b = first + r * seg + c, first + r * seg + (c + 1) % seg
                -- toujours tourne vers l'avant
                for _, t in { { a, b, b + seg }, { a, b + seg, a + seg } } do
                    local n = (face.verts[t[2]] - face.verts[t[1]]):Cross(face.verts[t[3]] - face.verts[t[1]])
                    table.insert(face.tris, if n.Z <= 0 then t else { t[1], t[3], t[2] })
                end
            end
        end
    end
    -- point de la peau a la position x, y ; out : distance devant la peau
    local function skinAt(x, y, out)
        local dx, dy, p = x / 0.325, y / 0.375, nil
        for _ = 1, 3 do
            p = headPoint(V(dx, dy, -math.sqrt(math.max(0.02, 1 - dx * dx - dy * dy))))
            dx += (x - p.X) / 0.325
        end
        return V(x, y, p.Z - out)
    end
    -- trait souple pose sur la peau : at(t) donne x, y, demi-hauteur et relief
    local function stroke(steps, color, at)
        grid(7, steps, false, function(r, c)
            local x, y, thick, out = at(c / (steps - 1))
            local a = (r / 6 - 0.5) * math.pi
            return skinAt(x, y + math.sin(a) * thick, out * math.cos(a) - 0.002), color
        end)
    end

    local E = 1.36 -- grands yeux d'enfant
    local R, EY = 0.066 * E, -0.014
    for side = -1, 1, 2 do
        local cx = side * 0.122
        local center = V(cx, EY, skinAt(cx, EY, 0).Z + R - 0.02)
        -- globe : pupille, iris, cerne de l'iris, blanc
        local radii = { 0.0005, 0.0125, 0.0135, 0.025, 0.033, 0.0375, 0.039, 0.046, 0.056, 0.064 }
        local white, iris = C(244, 240, 236), look.eyes
        local tint = { C(10, 8, 8), C(10, 8, 8), shade(iris, 0.8), shade(iris, 1.35), iris, shade(iris, 0.4), white, white, shade(white, 0.92), shade(white, 0.8) }
        grid(#radii, 28, true, function(r, c)
            local a, k = c / 28 * TAU, radii[r + 1] * E
            local x, y = math.cos(a) * k + side * 0.001, math.sin(a) * k + 0.001
            return center + V(x, y, -math.sqrt(math.max(0, R * R - x * x - y * y))), tint[r + 1]
        end)
        -- reflet de lumiere
        grid(3, 12, true, function(r, c)
            local a, k = c / 12 * TAU, r * 0.0062 + 0.0002
            local x, y = 0.018 + math.cos(a) * k + side * 0.001, 0.016 + math.sin(a) * k
            return center + V(x, y, -math.sqrt(R * R - x * x - y * y) - 0.002), C(255, 255, 255)
        end)
        -- paupieres : du bord de l'oeil (sombre, avec les cils) jusqu'a la peau
        for _, up in { 1, -1 } do
            local steps = if up > 0 then { -1, 0, 0.1, 0.16, 0.4, 0.55, 0.75, 1 } else { -1, 0, 0.12, 0.4, 0.7, 1 }
            grid(#steps, 21, false, function(r, c)
                local u, k = c / 10 - 1, steps[r + 1]
                local open = 1 - math.abs(u) ^ 2.3
                local edge = (if up > 0 then math.min(0.039 * open, 0.026 + 0.008 * u * side) else -0.027 * open) * E + 0.011 * u * side
                local outer = up * ((0.053 * math.sqrt(math.max(0, 1 - (u * 0.93) ^ 2)) + 0.008) * E)
                local s = math.max(0, k)
                local x, y = u * 0.066 * E, edge + (outer - edge) * s
                local shell = center.Z - math.sqrt(math.max(0.0006, (R + (if k < 0 then -0.002 else 0.006)) ^ 2 - x * x - y * y))
                local skinZ = skinAt(cx + x, EY + y, 0.0025).Z
                local z = shell + (skinZ - shell) * smooth(0.35, 1, math.max(s, math.abs(u) ^ 4))
                local base = look.skin:Lerp(C(150, 84, 66), 0.16 * bump(x, y, 0.09, 0.06)) -- comme la peau autour
                local color = base
                if up > 0 then
                    color = if r <= 2 then DARK elseif r == 5 then shade(base, 0.8) else base -- cils, pli
                elseif r <= 1 then
                    color = shade(look.skin:Lerp(C(190, 96, 84), 0.45), 0.8)
                end
                return V(cx + x, EY + y, z), color
            end)
        end
        table.insert(face.blobs, { cf = CFrame.new(cx, EY, center.Z - R + 0.02), size = V(0.11, 0.06, 0.06), color = white })
        table.insert(face.blobs, { cf = CFrame.new(cx, EY, center.Z - R + 0.005), size = V(0.055, 0.055, 0.05), color = iris })
        -- sourcil epais, plus bas vers le nez ; un trait rase d'un cote
        local function brow(from, to)
            stroke(11, look.hair, function(c)
                local t = from + (to - from) * c
                local ends = math.min(1, 0.3 + math.min(c, 1 - c) * 7)
                return side * (0.045 + 0.15 * t), EY + 0.073 + 0.046 * math.min(1, t / 0.72) - 0.022 * math.max(0, t - 0.72) / 0.28, 0.0175 * (1 - 0.55 * t) * ends, 0.011
            end)
        end
        if side > 0 then
            brow(0, 0.6)
            brow(0.7, 1)
        else
            brow(0, 1)
        end
    end
    return face
end

-- Masque en tissu noir : du haut du nez jusque sous le menton
local function buildMask()
    local mask = newMesh("Mask", "head", Enum.Material.Fabric)
    local rows, columns = 26, 61
    for r = 0, rows - 1 do
        for c = 0, columns - 1 do
            local u = c / (columns - 1) * 2 - 1
            local a = u * 1.75 -- jusque sous la capuche
            local top = -0.055 - 0.055 * smooth(0.06, 0.3, math.abs(u)) + 0.05 * smooth(0.4, 0.85, math.abs(u))
            local k = math.max(0, (r - 1) / (rows - 2))
            local y = top + (-0.36 - top) * k
            local flat = math.sqrt(math.max(0, 1 - (y / 0.375) ^ 2))
            local d = V(math.sin(a) * flat, y / 0.375, -math.cos(a) * flat)
            local p = headPoint(d)
            -- le tissu est tendu sur le nez et fait deux plis sur les joues
            local pleat = 0
            for _, at in { 0.34, 0.62 } do
                pleat += math.exp(-((k - at - 0.1 * math.abs(u)) / 0.035) ^ 2)
            end
            pleat *= smooth(0.08, 0.3, math.abs(u)) * smooth(1, 0.6, math.abs(u))
            local out = if r == 0 then -0.006 else 0.02 + 0.007 * pleat + 0.007 * math.exp(-((k - 0.05) / 0.04) ^ 2)
            local seam = math.exp(-(p.X / 0.007) ^ 2) * smooth(0.1, 0.3, k)
            p += d * out + V(0, 0, -0.018 * bump(p.X, y + 0.16, 0.11, 0.07) + 0.004 * seam)
            table.insert(mask.verts, p)
            local light = if r <= 2 then 1.7 else 1 + 0.5 * pleat - 0.4 * seam
            table.insert(mask.colors, shade(C(21, 21, 25), light))
        end
    end
    for r = 0, rows - 2 do
        for c = 0, columns - 2 do
            local a = r * columns + c + 1
            table.insert(mask.tris, { a, a + 1, a + columns + 1 })
            table.insert(mask.tris, { a, a + columns + 1, a + columns })
        end
    end
    table.insert(mask.blobs, { cf = CFrame.new(0, -0.2, -0.08), size = V(0.6, 0.34, 0.6), color = C(21, 21, 25) })
    return mask
end

local function buildHair(look)
    local hair = newMesh("Hair", "head", Enum.Material.Fabric)
    sphereGrid(hair, 48, 72, function(d)
        local p = headPoint(d)
        local a = math.atan2(d.X, -d.Z) -- 0 = devant, pi = derriere
        local back = math.abs(a) / math.pi
        local line = if back < 0.42 then 0.175 - 0.012 * math.cos(a * 5) - 0.05 * smooth(0.2, 0.4, back) else 0.125 - 0.34 * smooth(0.42, 0.72, back)
        if math.abs(back - 0.43) < 0.07 then
            line -= 0.12 * (1 - math.abs(back - 0.43) / 0.07) -- pattes
        end
        local mask = smooth(line - 0.02, line + 0.035, p.Y)
        local strand = math.noise(d.X * 16, d.Z * 5, d.Y * 3) + 0.6 * math.noise(d.X * 34, d.Z * 9, 4)
        local volume = 0.035 + 0.075 * smooth(0.12, 0.36, p.Y) * (1 - 0.35 * back)
        if look.hood then
            volume *= 0.35 + 0.5 * smooth(0.3, 0.2, p.Y) * smooth(0.45, 0.2, back) -- aplatis sous la capuche
            strand *= 0.6
        end
        -- sous la ligne des cheveux, la surface rentre dans la tete
        return p * (0.8 + 0.2 * mask) + d * (mask * (volume + strand * 0.028)), shade(look.hair, 0.95 + strand * 0.55)
    end)
    table.insert(hair.blobs, { cf = CFrame.new(0, 0.17, 0.03), size = V(0.66, 0.56, 0.74), color = look.hair })
    table.insert(hair.blobs, { cf = CFrame.new(0, 0.02, 0.16), size = V(0.62, 0.58, 0.5), color = look.hair })
    return hair
end

-- Surface de la capuche dans la direction d : ronde, avec une pointe derriere
local PEAK = V(0, 0.5, 0.86).Unit
local function hoodPoint(d)
    local fold = math.noise(d.X * 3, d.Y * 5, d.Z * 3 + 7) + 0.5 * math.noise(d.X * 8, d.Y * 9, d.Z * 8)
    local out = V(d.X * (if cartoon then 0.44 else 0.395), d.Y * (if d.Y > 0 then 0.5 else 0.52), d.Z * (if d.Z < 0 then 0.4 else 0.47))
    out *= 1 + (if cartoon then 0.02 else 0.05) * fold
    if cartoon then
        out += V(0, 0.03, 0.15) * math.max(0, d:Dot(PEAK)) ^ 3 -- la pointe
    end
    return out, fold
end

-- Capuche relevee : enveloppe la tete, ouverte devant le visage
local function buildHood(look)
    local hood = newMesh("Hood", "head", Enum.Material.Fabric)
    sphereGrid(hood, 56, 72, function(d)
        local p = headPoint(d)
        local x, y = d.X * 0.285, d.Y * 0.385
        local e = (x / (if cartoon then 0.262 else 0.225)) ^ 2 + ((y + 0.035) / 0.315) ^ 2
        local front = smooth(-0.05, 0.3, -d.Z)
        local open = smooth(1.2, 0.95, e) * front
        local rim = math.exp(-((e - 1.4) / 0.3) ^ 2) * front
        local out, fold = hoodPoint(d)
        -- couture au milieu : un creux entre deux bourrelets
        local seam = if cartoon then smooth(0.2, -0.2, -d.Z) * (math.exp(-((math.abs(d.X) - 0.13) / 0.05) ^ 2) - math.exp(-(d.X / 0.05) ^ 2)) else 0
        out += d * 0.014 * seam
        -- le haut retombe un peu vers l'arriere, le bord forme un ourlet
        out += V(0, 0, (if cartoon then 0 else 0.05) * smooth(0.2, 1, d.Y)) + d * (if cartoon then 0.045 else 0.03) * rim
        local color = shade(look.top, (1 + (if cartoon then 0.07 else 0.14) * fold + 0.25 * seam) * (1 - 0.25 * math.exp(-((e - 1.75) / 0.12) ^ 2) * front))
        if look.accent then
            color = color:Lerp(look.accent, smooth(1.36, 1.26, e) * front) -- doublure de couleur
        end
        return out:Lerp(p * 0.8, open), color:Lerp(look.topDark, open)
    end)
    for _, b in {
        { V(0, 0.1, 0.12), V(0.82, 0.9, 0.74) }, { V(0, 0.38, -0.1), V(0.62, 0.24, 0.6) },
        { V(0.3, 0, -0.1), V(0.2, 0.84, 0.6) }, { V(-0.3, 0, -0.1), V(0.2, 0.84, 0.6) }, { V(0, -0.42, -0.02), V(0.6, 0.24, 0.66) },
    } do
        table.insert(hood.blobs, { cf = CFrame.new(b[1]), size = b[2], color = look.top })
    end
    return hood
end

-- Casque audio porte par-dessus la capuche
local function buildHeadphones(look)
    local set = newMesh("Headphones", "head", Enum.Material.SmoothPlastic)
    local first, rows, seg = #set.verts + 1, 25, 12
    local wide = if cartoon then 0.49 else 0.44
    local ring = look.ring or look.metal or C(210, 212, 218)
    for i = 0, rows - 1 do
        local a = math.pi * i / (rows - 1)
        local out = V(math.cos(a), math.sin(a), 0)
        for s = 0, seg - 1 do
            local b = s / seg * TAU
            local p = V(out.X * wide, out.Y * 0.56, 0.02) + out * (math.cos(b) * 0.032) + V(0, 0, math.sin(b) * 0.085)
            table.insert(set.verts, p)
            table.insert(set.colors, if math.abs(math.sin(b)) < 0.35 then look.accent else C(30, 31, 36))
        end
        if i % 3 == 0 then
            table.insert(set.blobs, { cf = CFrame.new(out.X * 0.44, out.Y * 0.56, 0.02), size = V(0.16, 0.16, 0.16), color = C(30, 31, 36) })
        end
    end
    stitch(set, first, rows, seg)
    for side = -1, 1, 2 do
        loft(set, { { 0.075, 0.14, 0.165 }, { 0.06, 0.18, 0.21 }, { 0.03, 0.2, 0.23 }, { -0.05, 0.2, 0.23 }, { -0.08, 0.16, 0.19 } }, {
            fixed = true, seg = 28, sub = 4, cf = CFrame.new(side * wide, -0.01, 0.02) * CFrame.Angles(0, 0, -side * math.pi / 2), color = function(_, _, p)
                local r = math.sqrt(p.X * p.X + p.Z * p.Z)
                return if p.Y > 0.05 and r < 0.06 then ring elseif p.Y > 0.05 and r < 0.15 then C(24, 25, 29) elseif p.Y > 0.04 then ring else C(30, 31, 36)
            end,
        })
    end
    return set
end

-- ===== Corps =====
-- look.scale = taille, girth = corpulence, young = visage jeune, hood = capuche
-- look : skin, hair, top, topDark, pants, shoe, sole, vest (facultatif)
function Body.build(look)
    girth, young, cartoon = look.girth or 1, look.young or false, look.cartoon or false
    local M = Enum.Material
    local pieces = {}
    local function add(mesh)
        computeNormals(mesh)
        if look.paint and mesh.material == M.Fabric and mesh.name ~= "Hair" and mesh.name ~= "Mask" then
            for i, color in mesh.colors do
                mesh.colors[i] = look.paint(mesh.verts[i], color, mesh.name)
            end
            for _, b in mesh.blobs do
                b.color = look.paint(b.cf.Position, b.color, mesh.name)
            end
        end
        mesh.material = if mesh.name == "Mask" then mesh.material else look.material or mesh.material
        table.insert(pieces, mesh)
        return mesh
    end

    local function denim(side)
        return function(t, a)
            -- usure devant, couture sur le cote
            local front = math.max(0, -math.sin(a))
            local color = look.pants:Lerp(look.pantsWorn, 0.55 * front * bump(t - 0.45, 0, 0.3, 1))
            if side and math.abs(math.cos(a) * side - 1) < 0.02 then
                color = shade(color, 0.72)
            end
            return color
        end
    end
    local function top(t, a, p)
        if look.vest and p.Y > 0.1 and p.Y < 1.42 then
            local band = math.abs(p.Y - 0.5) < 0.07 or math.abs(p.Y - 0.85) < 0.07
            return if band then C(206, 210, 214) else look.vest
        end
        local color = if p.Y < -0.13 then look.topDark else look.top
        if look.accent then
            -- empiecement fonce aux epaules, lisere de couleur
            if p.Y > 1.3 then
                return look.yoke
            elseif p.Y > 1.25 then
                return look.accent
            end
        end
        if math.abs(p.X) < 0.022 and math.sin(a) < 0 then
            color = look.topDark -- fermeture eclair
        end
        -- poche kangourou
        if not look.vest and math.sin(a) < -0.3 and p.Y > 0.1 and p.Y < 0.5 and math.abs(math.abs(p.X) - (0.42 - p.Y * 0.3)) < 0.025 then
            color = shade(color, 0.7)
        end
        return color
    end

    local pelvis = newMesh("Pelvis", "root", M.Fabric)
    loft(pelvis, { { 0.3, 0.4, 0.27 }, { 0.1, 0.48, 0.33, 0, 0.02 }, { -0.14, 0.55, 0.37, 0, 0.04 }, { -0.34, 0.42, 0.3, 0, 0.02 } }, { folds = 0.03, color = denim() })
    add(pelvis)

    local chest = newMesh("Chest", "spine", M.Fabric)
    local torso = {
        { 1.63, 0.2, 0.2, 0, 0.03 }, { 1.53, 0.4, 0.26, 0, 0.03 }, { 1.4, 0.58, 0.31, 0, 0.02 }, { 1.1, 0.635, 0.38 },
        { 0.75, 0.6, 0.385, 0, -0.01 }, { 0.35, 0.56, 0.37, 0, -0.01 }, { 0, 0.595, 0.415 }, { -0.14, 0.58, 0.41, 0, 0.01 }, { -0.3, 0.57, 0.405, 0, 0.02 },
    }
    loft(chest, torso, { seg = if cartoon then 84 elseif look.accent then 64 else 48, sub = if cartoon then 13 else 9, square = 0.86, folds = 0.03, wide = look.topWide, color = top })
    if not look.vest then
        -- col de la capuche, cordons
        loft(chest, { { 0.32, 0.1, 0.1 }, { 0.15, 0.15, 0.14, 0, 0.02 }, { -0.15, 0.15, 0.14, 0, 0.02 }, { -0.32, 0.1, 0.1 } }, {
            folds = 0.12, cf = CFrame.new(0, 1.5, 0.27) * CFrame.Angles(0, 0, math.pi / 2), color = function()
                return shade(look.top, 0.92)
            end,
        })
        for side = -1, 1, 2 do
            loft(chest, { { 0.3, 0.1, 0.1, side * 0.01 }, { 0, 0.13, 0.11 }, { -0.25, 0.06, 0.07 } }, {
                folds = 0.08, cf = CFrame.new(side * 0.25, 1.55, 0.02) * CFrame.Angles(math.pi / 2, 0, 0), color = function()
                    return shade(look.top, 0.92)
                end,
            })
            loft(chest, { { 0.18, 0.012, 0.012 }, { -0.18, 0.012, 0.012 } }, {
                seg = 6, sub = 2, cf = CFrame.new(side * 0.1, 1.2, -0.4), color = function()
                    return look.cord or C(214, 210, 202)
                end,
            })
        end
    end
    add(chest)

    local neck = newMesh("Neck", "spine", M.SmoothPlastic)
    loft(neck, { { 1.95, 0.17, 0.18, 0, 0.03 }, { 1.72, 0.165, 0.17, 0, 0.04 }, { 1.55, 0.22, 0.2, 0, 0.04 } }, { color = function()
        return shade(look.skin, 0.9)
    end })
    add(neck)
    add(buildHead(look))
    if cartoon then
        add(buildFace(look))
        add(buildMask())
    end
    if not look.cap then
        add(buildHair(look))
        if look.hood then
            add(buildHood(look))
        end
        if look.accent then
            add(buildHeadphones(look))
        end
    else
        local cap = newMesh("Cap", "head", M.Fabric)
        loft(cap, { { 0.42, 0.2, 0.24 }, { 0.36, 0.33, 0.37, 0, 0.01 }, { 0.24, 0.32, 0.37, 0, 0.02 }, { 0.14, 0.305, 0.365, 0, 0.02 } }, { fixed = true, seg = 32, color = function(_, _, p)
            return if p.Y < 0.22 then shade(look.cap, 0.6) else look.cap
        end })
        loft(cap, { { 0.02, 0.24, 0.17 }, { -0.01, 0.26, 0.19 } }, { fixed = true, seg = 24, sub = 2, cf = CFrame.new(0, 0.16, -0.38) * CFrame.Angles(-0.25, 0, 0), color = function()
            return C(20, 20, 22)
        end })
        add(cap)
    end

    for side = -1, 1, 2 do
        local tag = if side > 0 then "R" else "L"
        local function stripe(a)
            -- deux bandes le long de la manche
            local out = math.cos(a) * side
            return look.accent and out > 0.8 and out < 0.97
        end
        local function sleeve(t, a)
            if t < 0.88 and stripe(a) then
                return look.accent
            end
            return if t > 0.9 then look.topDark else look.top
        end
        local upper = newMesh("UpperArm" .. tag, "arm" .. tag, M.Fabric)
        loft(upper, { { 0.16, 0.13, 0.17, -side * 0.1 }, { 0.02, 0.215, 0.23, -side * 0.03 }, { -0.14, 0.225, 0.24 }, { -0.4, 0.205, 0.225 }, { -0.75, 0.18, 0.19 }, { -1, 0.17, 0.18 } }, { folds = 0.055, sub = 7, seg = 40, wide = look.topWide, color = function(_, a)
            return if stripe(a) then look.accent else look.top
        end })
        add(upper)
        local fore = newMesh("ForeArm" .. tag, "fore" .. tag, M.Fabric)
        loft(fore, { { 0.06, 0.17, 0.18 }, { -0.2, 0.18, 0.185 }, { -0.5, 0.165, 0.17 }, { -0.74, 0.155, 0.16 }, { -0.81, 0.11, 0.115 }, { -0.9, 0.105, 0.11 } }, { folds = 0.055, sub = 7, seg = 40, wide = look.topWide, color = sleeve })
        add(fore)

        -- main a demi fermee : paume, 4 doigts, pouce
        local hand = newMesh("Hand" .. tag, "hand" .. tag, M.SmoothPlastic)
        local function skin(t)
            return shade(look.skin, 1 - 0.12 * t)
        end
        loft(hand, { { 0.06, 0.06, 0.075 }, { -0.06, 0.06, 0.1 }, { -0.2, 0.06, 0.13 }, { -0.29, 0.05, 0.125 } }, { seg = 16, color = skin })
        for finger = 0, 3 do
            local z = -0.095 + finger * 0.062
            local base = CFrame.new(0, -0.3, z) * CFrame.Angles(0, 0, -side * 0.75)
            local long = if finger == 3 then 0.11 else 0.14
            loft(hand, { { 0.03, 0.03, 0.03 }, { -long, 0.028, 0.028 } }, { seg = 8, sub = 2, cf = base, color = skin })
            loft(hand, { { 0, 0.028, 0.028 }, { -long * 0.9, 0.022, 0.022 } }, { seg = 8, sub = 2, cf = base * CFrame.new(0, -long, 0) * CFrame.Angles(0, 0, -side * 1.1), color = skin })
        end
        loft(hand, { { 0.02, 0.038, 0.038 }, { -0.1, 0.034, 0.034 }, { -0.2, 0.025, 0.025 } }, {
            seg = 10, sub = 3, cf = CFrame.new(-side * 0.03, -0.09, -0.1) * CFrame.Angles(0.6, 0, -side * 0.35), color = skin,
        })
        if look.handSize then -- mains rondes de dessin anime
            for i, v in hand.verts do
                hand.verts[i] = v * look.handSize
            end
            for _, b in hand.blobs do
                b.size *= look.handSize
                b.cf = b.cf.Rotation + b.cf.Position * look.handSize
            end
        end
        add(hand)

        local thigh = newMesh("Thigh" .. tag, "thigh" .. tag, M.Fabric)
        loft(thigh, { { 0.14, 0.24, 0.28, 0, 0.02 }, { -0.1, 0.3, 0.345, 0, 0.02 }, { -0.5, 0.27, 0.3 }, { -1, 0.215, 0.235 }, { -1.38, 0.2, 0.215 } }, { folds = 0.045, sub = 8, wide = look.pantsWide, color = denim(side) })
        if look.cargo then -- poche cargo et son rabat
            loft(thigh, { { 0.2, 0.06, 0.15 }, { 0.17, 0.085, 0.19 }, { -0.17, 0.085, 0.19 }, { -0.21, 0.06, 0.16 } }, {
                sub = 3, square = 0.6, folds = 0.03, cf = CFrame.new(side * 0.265 * (look.pantsWide or 1) * girth, -0.72, 0), color = function(_, _, p)
                    return shade(look.pants, if p.Y > 0.07 then 0.72 elseif p.Y > 0.04 then 0.5 else 0.88)
                end,
            })
        end
        add(thigh)
        local shin = newMesh("Shin" .. tag, "shin" .. tag, M.Fabric)
        loft(shin, { { 0.08, 0.185, 0.195, 0, -0.01 }, { -0.35, 0.205, 0.235, 0, 0.05 }, { -0.8, 0.17, 0.185, 0, 0.03 }, { -1.02, 0.17, 0.185, 0, 0.01 }, { -1.12, 0.125, 0.14 }, { -1.22, 0.12, 0.135 } }, { folds = 0.06, sub = 8, wide = look.pantsWide, color = denim(side) })
        add(shin)

        -- basket : tige, languette, semelle
        local foot = newMesh("Foot" .. tag, "foot" .. tag, M.Leather)
        local lie = CFrame.Angles(math.pi / 2, 0, 0) -- l'axe du volume va du talon vers la pointe
        loft(foot, { { 0.27, 0.12, 0.11, 0, 0.03 }, { 0.14, 0.15, 0.17, 0, 0 }, { -0.1, 0.16, 0.15, 0, 0.04 }, { -0.35, 0.175, 0.1, 0, 0.09 }, { -0.6, 0.13, 0.07, 0, 0.11 } }, {
            seg = 24, cf = CFrame.new(0, -0.1, 0) * lie, color = function(t, a)
                local lace = math.abs(t - 0.5) < 0.16 and math.abs(math.cos(a)) < 0.4 and math.sin(a) < 0 and math.floor(t * 40) % 2 == 0
                return if lace then look.sole elseif look.accent and (math.abs(math.cos(a)) > 0.6 and math.abs(t - 0.45 - math.cos(a) * 0.02) < 0.08 or t < 0.2) then look.accent else look.shoe
            end,
        })
        loft(foot, { { 0.3, 0.13, 0.04 }, { 0.1, 0.16, 0.05 }, { -0.35, 0.19, 0.045 }, { -0.64, 0.13, 0.035, 0, -0.02 } }, { seg = 20, square = 0.8, cf = CFrame.new(0, -0.265, 0) * lie, color = function()
            return look.sole
        end })
        loft(foot, { { 0.1, 0.13, 0.14 }, { -0.12, 0.14, 0.16 } }, { seg = 16, sub = 2, color = function()
            return shade(look.shoe, 0.7)
        end })
        if look.shoeSize then -- grosses baskets : agrandies autour de la semelle
            local k = look.shoeSize
            for i, v in foot.verts do
                foot.verts[i] = V(v.X * k, (v.Y + 0.31) * (0.5 + k / 2) - 0.31, v.Z * k)
            end
            for _, b in foot.blobs do
                b.size *= k
                b.cf = b.cf.Rotation + V(b.cf.X * k, b.cf.Y, b.cf.Z * k)
            end
        end
        add(foot)
    end
    return pieces
end

-- ===== Cape =====
-- Un tissu fait de bandes horizontales articulees ("cape1" en haut) : Human les
-- fait onduler. Chaque bande part de son bord haut, -Y vers le bas, +Z = dehors.
Body.CAPE_BANDS = 12
Body.CAPE_LENGTH = 2.6
function Body.buildCape(style)
    girth = 1
    local bands, sub, columns = Body.CAPE_BANDS, 4, 44
    local rows = bands * sub
    local seg = (columns + 1) * 2
    -- le tissu entier, a plat, pour des ombres continues d'une bande a l'autre
    local cloth = newMesh("Cape", "cape", Enum.Material.Fabric)
    for r = 0, rows do
        local v = r / rows
        local y = -v * Body.CAPE_LENGTH
        local half = 0.74 + 0.46 * v ^ 0.8
        for s = 0, seg - 1 do
            local inside = s > columns
            local u = if inside then (s - columns - 1) / columns * 2 - 1 else 1 - s / columns * 2
            local wave = math.cos(u * 15 + 0.9 * math.sin(u * 4 + 1) + 0.5 * v)
            local depth = (0.025 + 0.085 * v) * wave - 0.1 * u * u * (1 - v) ^ 2
            table.insert(cloth.verts, V(u * half, y, depth - (if inside then 0.03 else 0)))
            local color = if inside then style.lining else style.paint(u, v, u * half, y)
            table.insert(cloth.colors, shade(color, 0.9 + (if inside then -0.16 else 0.16) * wave))
        end
    end
    stitch(cloth, 1, rows + 1, seg)
    computeNormals(cloth)

    local pieces = {}
    for band = 1, bands do
        local piece = newMesh("Cape" .. band, "cape" .. band, Enum.Material.Fabric)
        piece.normals = {}
        local drop = V(0, (band - 1) / bands * Body.CAPE_LENGTH, 0)
        local from = (band - 1) * sub * seg
        for i = from + 1, from + (sub + 1) * seg do
            -- le bas de la bande passe un peu sous la suivante : aucun trou a la pliure
            local under = if band < bands and i > from + sub * seg then V(0, -0.075, -0.012) else Vector3.zero
            table.insert(piece.verts, cloth.verts[i] + drop + under)
            table.insert(piece.normals, cloth.normals[i])
            table.insert(piece.colors, cloth.colors[i])
        end
        stitch(piece, 1, sub + 1, seg)
        local v = (band - 0.5) / bands
        table.insert(piece.blobs, {
            cf = CFrame.new(0, -Body.CAPE_LENGTH / bands / 2, 0),
            size = V(1.5 + 0.9 * v, 0.42, 0.12), color = style.paint(0.3, v, 0.3, -v * Body.CAPE_LENGTH),
        })
        table.insert(pieces, piece)
    end

    -- col roule autour des epaules, deux attaches devant
    local collar = newMesh("CapeCollar", "spine", Enum.Material.Fabric)
    local around, tube = 48, 12
    for i = 0, around do
        local a = i / around * TAU
        local out = V(math.cos(a), 0, math.sin(a))
        local fold = 1 + 0.14 * math.sin(a * 11 + 2 * math.sin(a * 3))
        for s = 0, tube - 1 do
            local b = s / tube * TAU
            local center = V(out.X * 0.64, 1.5 + 0.06 * out.Z, out.Z * 0.47 + 0.1)
            table.insert(collar.verts, center + out * (math.cos(b) * 0.13 * fold) + V(0, math.sin(b) * 0.13 * fold, 0))
            table.insert(collar.colors, shade(style.paint(0.5, 0.12, 0.35, -0.36), 0.75 + 0.3 * fold - 0.1))
        end
        if i % 4 == 0 then
            table.insert(collar.blobs, { cf = CFrame.new(out.X * 0.64, 1.5, out.Z * 0.47 + 0.1), size = V(0.3, 0.26, 0.3), color = style.paint(0.5, 0.12, 0.35, -0.36) })
        end
    end
    stitch(collar, 1, around + 1, tube)
    computeNormals(collar)
    table.insert(pieces, collar)
    local clasp = newMesh("CapeClasp", "spine", Enum.Material.Metal)
    for side = -1, 1, 2 do
        loft(clasp, { { 0.03, 0.07, 0.07 }, { 0, 0.1, 0.1 }, { -0.03, 0.07, 0.07 } }, {
            seg = 16, sub = 2, cf = CFrame.new(side * 0.3, 1.46, -0.45) * CFrame.Angles(math.pi / 2, 0, 0), color = function()
                return style.trim
            end,
        })
    end
    computeNormals(clasp)
    table.insert(pieces, clasp)
    return pieces
end

-- Piece d'or : tranche crantee, bord biseaute, etoile taillee en relief.
-- Renvoie deux maillages : l'or et l'etoile (qui brille). L'axe est X.
function Body.buildCoin()
    local seg = 40
    local gold = newMesh("Coin", "coin", Enum.Material.SmoothPlastic)
    local star = newMesh("CoinStar", "coin", Enum.Material.Neon)
    gold.normals, star.normals = {}, {}
    local function face(mesh, a, b, c, color, out)
        if (b - a):Cross(c - a):Dot(out) < 0 then
            b, c = c, b
        end
        local first, normal = #mesh.verts, (b - a):Cross(c - a).Unit
        for i, v in { a, b, c } do
            mesh.verts[first + i], mesh.normals[first + i], mesh.colors[first + i] = v, normal, color
        end
        table.insert(mesh.tris, { first + 1, first + 2, first + 3 })
    end
    -- profil d'une face : { x, rayon }, du bord vers le centre, et la couleur de chaque bande
    local profile = { { 0.15, 1.2 }, { 0.21, 1.13 }, { 0.21, 0.95 }, { 0.12, 0.86 }, { 0.12, 0 } }
    local bands = { C(255, 222, 110), C(255, 190, 40), C(196, 112, 12), C(240, 150, 22) }
    local function ring(mesh, x1, r1, x2, r2, color, slope)
        local first = #mesh.verts
        for s = 0, seg - 1 do
            local a = s / seg * TAU
            local out = V(0, math.cos(a), math.sin(a))
            for k, p in { V(x1, 0, 0) + out * r1, V(x2, 0, 0) + out * r2 } do
                local i = first + s * 2 + k
                mesh.verts[i], mesh.normals[i] = p, (out * slope.Y + V(slope.X, 0, 0)).Unit
                mesh.colors[i] = if type(color) == "function" then color(s) else color
            end
        end
        for s = 0, seg - 1 do
            local a, b = first + s * 2 + 1, first + (s + 1) % seg * 2 + 1
            for _, t in { { a, b, b + 1 }, { a, b + 1, a + 1 } } do
                local p, q, r = mesh.verts[t[1]], mesh.verts[t[2]], mesh.verts[t[3]]
                local turn = (q - p):Cross(r - p):Dot(mesh.normals[t[1]])
                table.insert(mesh.tris, if turn >= 0 then t else { t[1], t[3], t[2] })
            end
        end
    end
    ring(gold, -0.15, 1.2, 0.15, 1.2, function(s)
        return if s % 2 == 0 then C(255, 200, 60) else C(176, 98, 8)
    end, V(0, 1, 0))
    for side = -1, 1, 2 do
        for i = 1, 4 do
            local a, b = profile[i], profile[i + 1]
            local dx, dr = b[1] - a[1], a[2] - b[2] -- pente de la bande
            ring(gold, side * a[1], a[2], side * b[1], math.max(b[2], 0.001), bands[i], V(side * dr, dx, 0))
        end
        local function point(k)
            local a = k / 10 * TAU
            local r = if k % 2 == 0 then 0.74 else 0.33
            return V(side * 0.125, math.cos(a) * r, math.sin(a) * r)
        end
        for k = 0, 9 do -- facettes claires et foncees, comme une pierre taillee
            face(star, V(side * 0.27, 0, 0), point(k), point(k + 1), if (k % 2 == 0) == (side > 0) then C(255, 246, 190) else C(255, 200, 70), V(side, 0, 0))
        end
    end
    return gold, star
end

-- Planche de skate galbee : grip dessus, bois sur la tranche, dessin dessous
function Body.buildDeck(accent, accent2)
    girth = 1
    local deck = newMesh("Deck", "deck", Enum.Material.SmoothPlastic)
    local rings = {}
    for _, r in { { 1.86, 0.2, 0.36 }, { 1.76, 0.42, 0.31 }, { 1.5, 0.55, 0.17 }, { 1.2, 0.585, 0.04 }, { 0.8, 0.59, 0 }, { 0, 0.58, 0 }, { -0.8, 0.59, 0 }, { -1.2, 0.585, 0.04 }, { -1.5, 0.55, 0.17 }, { -1.76, 0.42, 0.31 }, { -1.86, 0.2, 0.36 } } do
        table.insert(rings, { r[1], r[2], 0.06, 0, -r[3] })
    end
    loft(deck, rings, { seg = 56, sub = 9, square = 0.55, flat = true, cf = CFrame.Angles(math.pi / 2, 0, 0), color = function(_, a, p)
        if math.abs(math.cos(a)) > 0.985 then
            return C(214, 170, 112)
        elseif math.sin(a) < 0 then
            -- grip noir, bande et eclair
            return if math.abs(math.abs(p.Y) - 1.28) < 0.045 then accent2 else C(26, 27, 31)
        end
        local k = (p.Y + 1.86) / 3.72
        local stripe = math.floor((p.Y + p.X * 0.9) * 3.2) % 3
        return if stripe == 0 then C(244, 240, 232) else accent:Lerp(accent2, k)
    end })
    addBolt(deck, accent, 0, 0, 1.05, 1.9, function(x, y)
        return V(-x, 0.068, y)
    end)
    computeNormals(deck)
    return deck
end

return Body
