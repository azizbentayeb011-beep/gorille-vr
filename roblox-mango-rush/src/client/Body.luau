--[[
    COIN RUNNER - forme du corps humain
    Calcule les maillages (sommets, normales, couleurs, triangles) de chaque
    morceau du corps. Aucun objet n'est cree ici, voir Human.
    Unites : studs. Avant = -Z, droite = +X. Chaque morceau part de son articulation.
]]
local Body = {}

-- Finesse des maillages : reduite dans Roblox, qui compte les triangles (le site exporte avec 1)
Body.DETAIL = 0.57
local function fine(count, least)
    return math.max(least, math.round(count * Body.DETAIL))
end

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
-- opts : seg, sub, square, folds (plis du tissu), crease(y) (force des plis marques),
-- rib(y) (vrai sur un bord cotele), color(t, angle, p), cf
local function loft(mesh, rings, opts)
    local seg, sub = fine(opts.seg or 24, 8), fine(opts.sub or 5, 2)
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
            -- plis marques : de fins creux qui suivent le tissu, plus fort pres des articulations
            local crease, rib = 0, 0
            if opts.crease then
                local n1 = math.noise(ca * 0.9 + seed, ring[1] * 4.2 + sa * 1.1 + ca * 0.7, sa * 0.9)
                local n2 = math.noise(ca * 1.6, ring[1] * 7.5 - ca * 1.4, sa * 1.6 + seed)
                crease = (math.max(0, 1 - math.abs(n1) * 6) ^ 2 + 0.6 * math.max(0, 1 - math.abs(n2) * 6) ^ 2) * opts.crease(ring[1])
            end
            if opts.rib and opts.rib(ring[1]) then
                rib = if s % 4 < 2 then 1 else -1
                crease, fold = 0, fold * 0.4
            end
            local k = 1 + fold * folds - crease * 0.05 + rib * 0.014
            local x = math.sign(ca) * math.abs(ca) ^ power * ring[2] * k + ring[4]
            local z = math.sign(sa) * math.abs(sa) ^ power * ring[3] * k + ring[5]
            local p = V(x, ring[1], z)
            table.insert(mesh.verts, cf * p)
            table.insert(mesh.colors, shade(opts.color(t, a, p), (1 + fold * (if folds > 0 then 0.16 else 0)) * (1 - 0.34 * math.min(1, crease)) * (1 + 0.24 * rib)))
        end
    end
    stitch(mesh, first, #list, seg)

    -- version de secours (maillages refuses) : des cylindres bouts a bouts, avec des bouts ronds
    local wide = (if opts.fixed then 1 else girth) * (opts.wide or 1)
    local function blob(y, rx, rz, cx, cz, high, t, shape)
        local p = V((cx or 0) * wide, y, (cz or 0) * wide)
        table.insert(mesh.blobs, {
            cf = cf * CFrame.new(p), size = V(rx * 2 * wide, high, rz * 2 * wide), tube = shape == "tube", box = shape == "box",
            color = opts.color(t, -math.pi / 2, p + V(0.08, 0, 0)), -- a cote de la fermeture eclair
        })
    end
    local head, tail = rings[1], rings[n]
    local middle = rings[math.ceil(n / 2)]
    local high = head[1] - tail[1]
    if power < 0.5 then
        blob((head[1] + tail[1]) / 2, middle[2], middle[3], middle[4], middle[5], high, 0.5, "box")
        return
    elseif high < 0.35 then -- petit morceau : une seule boule
        blob((head[1] + tail[1]) / 2, middle[2], middle[3], middle[4], middle[5], high * 1.25 + 0.04, 0.5)
        return
    end
    for i = 1, n - 1 do
        local a, b = rings[i], rings[i + 1]
        local steps = math.clamp(math.ceil(math.max(math.abs(a[2] - b[2]), math.abs(a[3] - b[3])) / 0.02), 1, 6)
        for j = 1, steps do
            local t = (j - 0.5) / steps
            local function mix(k)
                return (a[k] or 0) + ((b[k] or 0) - (a[k] or 0)) * t
            end
            blob(mix(1), mix(2), mix(3), mix(4), mix(5), (a[1] - b[1]) / steps + 0.01, (i - 1 + t) / (n - 1), "tube")
        end
    end
    for _, ring in { head, tail } do
        blob(ring[1], ring[2], ring[3], ring[4], ring[5], math.min(ring[2], ring[3]) * 0.9, if ring == head then 0 else 1)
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

-- ===== Tete =====
local function headPoint(d)
    if cartoon then -- jeune : machoire nette, pommettes, nez bien dessine
        local x, y, z = d.X * 0.31, d.Y * 0.385, d.Z * 0.345
        if y < 0 then
            local t = -y / 0.385
            x *= 1 + 0.05 * bump(t - 0.35, 0, 0.35, 1) * smooth(0, 0.35, t) - 0.26 * t ^ 3.4
            z *= if z < 0 then 1 - 0.05 * t ^ 1.6 else 1 - 0.38 * t ^ 1.6
        else
            x *= 1 + 0.045 * math.sin(math.min(1, y / 0.385) * math.pi) ^ 2
        end
        if d.Z < 0 then
            local ax, push = math.abs(x), 0
            push += 0.01 * bump(x, y - 0.17, 0.17, 0.09) -- front
            push += 0.01 * bump(ax - 0.1, y - 0.068, 0.07, 0.022) -- arcade
            push -= 0.03 * bump(ax - 0.118, y + 0.012, 0.066, 0.046) -- orbites
            push += 0.03 * math.exp(-(x / 0.027) ^ 2) * smooth(0.05, -0.09, y) * smooth(-0.145, -0.105, y) -- arete du nez
            push += 0.036 * bump(x, y + 0.112, 0.034, 0.026) -- bout du nez
            push += 0.016 * bump(ax - 0.036, y + 0.12, 0.016, 0.016) -- narines
            push += 0.018 * bump(ax - 0.175, y + 0.085, 0.07, 0.05) -- pommettes
            push += 0.018 * bump(x, y + 0.2, 0.08, 0.034) -- bouche
            push -= 0.012 * bump(ax - 0.092, y + 0.195, 0.015, 0.02) -- coins du sourire
            push -= 0.012 * bump(x, y + 0.25, 0.05, 0.014)
            push += 0.026 * bump(x, y + 0.31, 0.075, 0.045) -- menton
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
    rows, seg = fine(rows, 8), fine(seg, 8)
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
                color = color:Lerp(C(196, 78, 56), 0.2 * bump(ax - 0.17, p.Y + 0.09, 0.07, 0.05)) -- joues
                color = color:Lerp(C(196, 78, 56), 0.16 * bump(p.X, p.Y + 0.115, 0.035, 0.03)) -- bout du nez
                color = color:Lerp(shade(skin, 0.72), 0.3 * bump(ax - 0.122, p.Y + 0.012, 0.09, 0.06)) -- creux des yeux
                color = color:Lerp(shade(skin, 0.35), 0.8 * bump(ax - 0.019, p.Y + 0.136, 0.011, 0.007)) -- narines
                color = color:Lerp(shade(skin, 0.7), 0.35 * bump(p.X, p.Y + 0.245, 0.05, 0.012)) -- sous la levre
            end
            color = shade(color, 1 + 0.025 * math.noise(p.X * 9, p.Y * 9, p.Z * 9))
            if d.Z < 0 then -- la peau s'ouvre derriere les paupieres
                local e = ((math.abs(p.X) - 0.118) / 0.095) ^ 2 + ((p.Y + 0.004) / 0.058) ^ 2
                p += V(0, 0, 0.075 * smooth(1, 0.62, e))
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
    if cartoon then
        table.insert(head.blobs, { cf = CFrame.new(0, 0.02, -0.03), size = V(0.62, 0.7, 0.64), color = skin })
    else
        table.insert(head.blobs, { cf = CFrame.new(0, 0.05, 0.02), size = V(0.57, 0.66, 0.68), color = skin })
        table.insert(head.blobs, { cf = CFrame.new(0, -0.15, -0.08), size = V(0.44, 0.46, 0.5), color = skin })
        table.insert(head.blobs, { cf = CFrame.new(0, -0.03, -0.36), size = V(0.09, 0.17, 0.14), color = shade(skin, 0.95) })
        table.insert(head.blobs, { cf = CFrame.new(0, -0.19, -0.31), size = V(0.17, 0.06, 0.06), color = C(164, 92, 84) })
    end
    for side = -1, 1, 2 do
        -- oreilles
        loft(head, if cartoon then { { 0.09, 0.022, 0.035 }, { 0.06, 0.036, 0.062 }, { 0.01, 0.038, 0.06 }, { -0.045, 0.03, 0.042 }, { -0.09, 0.02, 0.022 } } else { { 0.085, 0.02, 0.04 }, { 0.03, 0.03, 0.06 }, { -0.04, 0.026, 0.045 }, { -0.085, 0.018, 0.022 } }, {
            fixed = true, seg = 12, sub = 3, cf = CFrame.new(side * (if cartoon then 0.315 else 0.29), if cartoon then -0.03 else 0, 0.03) * CFrame.Angles(0.15, side * 0.35, 0),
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

-- Visage : vrais yeux avec paupieres et cils, sourcils nets (le reste est sous la cagoule)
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
        local dx, dy, p = x / 0.31, y / 0.385, nil
        for _ = 1, 3 do
            p = headPoint(V(dx, dy, -math.sqrt(math.max(0.02, 1 - dx * dx - dy * dy))))
            dx += (x - p.X) / 0.31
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

    local E = 1.45
    local R, EY = 0.066 * E, -0.01
    for side = -1, 1, 2 do
        local cx = side * 0.118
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
                local edge = (if up > 0 then math.min(0.038 * open, 0.027 + 0.003 * u * side) else -0.027 * open) * E + 0.005 * u * side
                local outer = up * ((0.053 * math.sqrt(math.max(0, 1 - (u * 0.93) ^ 2)) + 0.008) * E)
                local s = math.max(0, k)
                local x, y = u * 0.066 * E, edge + (outer - edge) * s
                local shell = center.Z - math.sqrt(math.max(0.0006, (R + (if k < 0 then -0.002 else 0.006)) ^ 2 - x * x - y * y))
                local skinZ = skinAt(cx + x, EY + y, if r == #steps - 1 or c == 0 or c == 20 then -0.003 else 0.0015).Z
                local z = shell + (skinZ - shell) * smooth(0.35, 1, math.max(s, math.abs(u) ^ 4))
                local base = look.skin:Lerp(shade(look.skin, 0.72), 0.3 * bump(x, y, 0.09, 0.06)) -- comme la peau autour
                local color = base
                if up > 0 then
                    color = if r <= 2 then DARK elseif r == 5 then shade(base, 0.8) else base -- cils, pli
                elseif r <= 1 then
                    color = shade(look.skin:Lerp(C(170, 76, 64), 0.4), 0.75)
                end
                return V(cx + x, EY + y, z), color
            end)
        end
        table.insert(face.blobs, { cf = CFrame.new(cx, EY, center.Z - R + 0.02), size = V(0.11, 0.06, 0.06), color = white })
        table.insert(face.blobs, { cf = CFrame.new(cx, EY, center.Z - R + 0.005), size = V(0.055, 0.055, 0.05), color = iris })
        -- sourcil epais et net, qui s'affine vers la tempe
        stroke(15, look.hair, function(c)
            local ends = math.min(1, 0.45 + math.min(c, 1 - c) * 8)
            return side * (0.046 + 0.145 * c), EY + 0.106 + 0.017 * math.sin(c * math.pi * 0.72), 0.0185 * (1 - 0.6 * c ^ 1.6) * ends, 0.01
        end)
    end
    return face
end

-- Cagoule : tout le visage sauf une fente pour les yeux
local function buildMask(look)
    local mask = newMesh("Mask", "head", Enum.Material.Fabric)
    local color = look.mask
    sphereGrid(mask, 84, 96, function(d)
        local p = headPoint(d)
        local y = p.Y - 0.006 - 0.02 * math.cos(p.X * 9) -- la fente descend un peu sur le nez
        local wide, high = 0.272, if y > 0 then 0.145 else 0.098
        local e = (p.X / wide) ^ 2 + (y / high) ^ 2
        local front = smooth(0, 0.25, -d.Z)
        local open = smooth(1.16, 0.74, e) * front
        if look.locks then -- tete nue : le masque ne couvre que le bas du visage
            open = math.max(open, smooth(-0.03, 0.01, y))
        end
        local rim = math.exp(-((e - 1.3) / 0.22) ^ 2) * front
        -- plis en travers des joues et du front
        local n = math.noise(p.X * 3 + 2, p.Y * 11 + math.abs(p.X) * 9, 5)
        local crease = math.max(0, 1 - math.abs(n) * 5) ^ 2 * (1 - open)
        local under = smooth(-0.13, -0.2, p.Y) * smooth(0, 0.5, -d.Z) -- le tissu est tendu sur la bouche
        p = p:Lerp(V(p.X, p.Y, d.Z * 0.345 * (1 + 0.05 * p.Y / 0.385) - 0.028 * math.exp(-(p.X / 0.13) ^ 2)), 0.85 * under)
        local out = p + d * (0.024 + 0.014 * rim - 0.012 * crease)
        return out:Lerp(p * 0.78, open), shade(color, (1.05 - 0.32 * crease + 0.18 * rim) * (1 - 0.5 * open))
    end)
    table.insert(mask.blobs, { cf = CFrame.new(0, -0.2, -0.06), size = V(0.66, 0.42, 0.68), color = color })
    if not look.locks then
        table.insert(mask.blobs, { cf = CFrame.new(0, 0.25, -0.02), size = V(0.66, 0.26, 0.66), color = color })
    end
    return mask
end

-- Surface de la capuche dans la direction d : ronde, avec une pointe derriere
local PEAK = V(0, 0.5, 0.86).Unit
local function hoodPoint(d)
    local fold = math.noise(d.X * 3, d.Y * 5, d.Z * 3 + 7) + 0.5 * math.noise(d.X * 8, d.Y * 9, d.Z * 8)
    local out = V(d.X * (if cartoon then 0.44 - 0.07 * math.abs(d.Y) else 0.395), d.Y * (if cartoon then (if d.Y > 0 then 0.455 else 0.5) elseif d.Y > 0 then 0.5 else 0.52), d.Z * (if d.Z < 0 then (if cartoon then 0.375 else 0.4) elseif cartoon then 0.415 else 0.47))
    out *= 1 + (if cartoon then 0.02 else 0.05) * fold
    if cartoon then
        out *= 1.1
        out += V(0, 0.07, 0.1) * math.max(0, d:Dot(PEAK)) ^ 3 + V(0, 0.1, 0) * math.max(0, d.Y) ^ 5 -- la pointe
        out += V(0, 0.03, -0.075) * smooth(0.1, 0.75, -d.Z) * smooth(-0.6, 0.5, d.Y) -- le bord avance au-dessus du front
    end
    return out, fold
end

-- Contour arrondi donne par ses cotes { normale x, normale y, distance }, dans la direction (x, y)
local function outline(edges, x, y, power)
    power = power or 10
    local sum = 0
    for _, e in edges do
        sum += math.max(0, (math.abs(x) * e[1] + y * e[2]) / e[3]) ^ power
    end
    return sum ^ (-1 / power)
end
-- la capuche : arrondie en haut, tres large en bas, ferme en V sous le menton
local HULL = { { 0.83, 0.56, 0.45 }, { 0.36, -0.933, 0.46 }, { 1, 0, 0.61 }, { 0, 1, 0.53 } }
-- l'ouverture : la meme forme en plus petit, juste au-dessus des sourcils
local OPENING = { { 0.75, 0.66, 0.25 }, { 0.42, -0.907, 0.385 }, { 1, 0, 0.4 }, { 0, 1, 0.245 } }

-- Distance du tissu de la capuche a son axe : t de 0 (derriere la tete) a 1 (cotes), puis 2 (bord)
local function hoodAt(x, y, t)
    local hull = outline(HULL, x, y, 5)
    local function narrow(high) -- le haut est un peu moins profond
        return 1 - 0.22 * smooth(-0.1, 0.55, high)
    end
    if t < 1 then
        local a = t * math.pi / 2
        local radius = hull * math.sin(a) ^ 0.9
        return radius, 0.06 + 0.44 * math.cos(a) * narrow(y * radius)
    end
    t -= 1
    local edge = -0.33 - 0.08 * math.max(0, y) ^ 2 - 0.05 * math.max(0, -y) ^ 2
    return hull + (outline(OPENING, x, y) + 0.055 - hull) * t ^ 1.5, 0.06 + (edge - 0.06) * t
end

-- Anneaux de l'arriere de la tete jusqu'au bord, un gros ourlet, puis la doublure sombre
-- qui rentre vers le visage
local BACK, SIDE, RIM, LINING = 20, 14, 12, 8
local function buildCartoonHood(look)
    local hood = newMesh("Hood", "head", Enum.Material.Fabric)
    local seg = fine(80, 8)
    local rows = BACK + SIDE + RIM + LINING
    for r = 0, rows - 1 do
        for i = 0, seg - 1 do
            local a = i / seg * TAU
            local x, y = math.cos(a), -math.sin(a)
            local hole = outline(OPENING, x, y)
            local _, edge = hoodAt(x, y, 2)
            local radius, z, tone, inside
            if r < BACK + SIDE then
                radius, z = hoodAt(x, y, if r < BACK then r / BACK else 1 + (r - BACK) / (SIDE - 1))
                tone, inside = 1 - 0.3 * smooth(BACK + SIDE - 4, BACK + SIDE - 2, r), 0 -- couture derriere l'ourlet
            elseif r < BACK + SIDE + RIM then -- ourlet
                local t = (r - BACK - SIDE + 1) / RIM * math.pi
                radius = hole + 0.005 + 0.06 * math.cos(t)
                z = edge - 0.07 * math.sin(t)
                tone, inside = 1.3, smooth(0.7, 0.8, t / math.pi)
            else -- doublure
                local t = (r - BACK - SIDE - RIM + 1) / LINING
                local hug = 1 / math.sqrt((x / 0.325) ^ 2 + (y / 0.4) ^ 2)
                radius = (hole - 0.055) + (hug - hole + 0.055) * t
                z = edge + (-0.06 - edge) * t
                tone, inside = 0.5 * (1 - t) ^ 2 + 0.05, 1
            end
            local fold = math.noise(x * 3, y * 4, z * 4 + 7) + 0.4 * math.noise(x * 8, y * 9, z * 8)
            radius *= 1 + 0.01 * fold * (1 - inside)
            local seam = math.exp(-(x / 0.03) ^ 2) * (if y > 0 then 1 else 0) * (1 - inside) * (if r < BACK + SIDE then 1 else 0)
            local color = shade(look.top, tone * (1 + 0.06 * fold) * (1 - 0.4 * seam))
            if r >= BACK + SIDE then
                color = color:Lerp(shade(look.accent or look.topDark, math.min(1, tone)), inside)
            end
            table.insert(hood.verts, V(x * radius, y * radius - 0.008 * seam, z))
            table.insert(hood.colors, color)
        end
    end
    stitch(hood, 1, rows, seg)
    table.insert(hood.blobs, { cf = CFrame.new(0, 0.05, 0.16), size = V(1, 1.06, 0.9), color = look.top })
    table.insert(hood.blobs, { cf = CFrame.new(0, -0.34, 0.1), size = V(0.94, 0.36, 0.8), color = look.top })
    for i = 1, 20 do -- le bord, autour du visage
        local a = i / 20 * TAU
        table.insert(hood.blobs, { cf = CFrame.new(0.37 * math.cos(a), 0.01 + 0.42 * math.sin(a), -0.14) * CFrame.Angles(0, 0, a), size = V(0.17, 0.2, 0.3), color = shade(look.top, 1.25) })
    end
    return hood
end

-- Capuche relevee : enveloppe la tete, ouverte devant le visage
local function buildHood(look)
    local hood = newMesh("Hood", "head", Enum.Material.Fabric)
    sphereGrid(hood, 56, 72, function(d)
        local p = headPoint(d)
        local x, y = d.X * 0.285, d.Y * 0.385
        local e = (x / (if cartoon then 0.275 else 0.225)) ^ 2 + ((y + 0.035) / 0.315) ^ 2
        local front = smooth(-0.05, 0.3, -d.Z)
        local open = smooth(1.2, 0.95, e) * front
        local rim = math.exp(-((e - 1.4) / 0.3) ^ 2) * front
        local out, fold = hoodPoint(d)
        -- couture au milieu : un creux entre deux bourrelets
        local seam = if cartoon then smooth(0.2, -0.2, -d.Z) * (math.exp(-((math.abs(d.X) - 0.13) / 0.05) ^ 2) - math.exp(-(d.X / 0.05) ^ 2)) else 0
        out += d * 0.008 * seam
        -- le haut retombe un peu vers l'arriere, le bord forme un ourlet
        out += V(0, 0, (if cartoon then 0 else 0.05) * smooth(0.2, 1, d.Y)) + d * (if cartoon then 0.024 else 0.03) * rim
        local color = shade(look.top, (1 + (if cartoon then 0.07 else 0.14) * fold + 0.25 * seam) * (1 - 0.25 * math.exp(-((e - 1.75) / 0.12) ^ 2) * front))
        if look.accent then
            color = color:Lerp(look.accent, smooth(1.36, 1.26, e) * front) -- doublure de couleur
        end
        if look.line then -- lisere au bord et sur la couture du milieu
            local edge = math.exp(-((e - 1.5) / 0.055) ^ 2) * front
            local middle = smooth(0.035, 0.02, math.abs(d.X)) * smooth(1.6, 1.8, e + 3 * smooth(0.1, -0.1, -d.Z)) * smooth(-0.1, 0.1, d.Y)
            color = color:Lerp(look.line, math.max(edge, middle))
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

-- ===== Accessoires de tete =====
-- Tube qui suit path(t), de rayon radius(t) et de couleur color(t), t de 0 a 1
local function tube(mesh, rows, seg, path, radius, color)
    local first = #mesh.verts + 1
    for r = 0, rows - 1 do
        local t = r / (rows - 1)
        local along = (path(t + 0.01) - path(t - 0.01)).Unit
        local right = along:Cross(if math.abs(along.Z) > 0.9 then V(0, 1, 0) else V(0, 0, 1)).Unit
        local up = along:Cross(right)
        local center, size, tint = path(t), radius(t), color(t)
        for s = 0, seg - 1 do
            local a = s / seg * TAU
            table.insert(mesh.verts, center + (right * math.cos(a) + up * math.sin(a)) * size)
            table.insert(mesh.colors, tint)
        end
    end
    stitch(mesh, first, rows, seg)
end

-- Chevelure en locks : un casque de cheveux, puis des meches qui partent en rond et retombent
local function buildLocks(look)
    local hair = newMesh("Hair", "head", Enum.Material.Fabric)
    sphereGrid(hair, 40, 48, function(d)
        local p = headPoint(d)
        local line = 0.19 - 0.42 * smooth(-0.35, 0.3, d.Z) -- plus bas derriere que sur le front
        local on = smooth(line - 0.03, line + 0.03, p.Y)
        return (p * 0.8):Lerp(p * 1.03 + d * 0.035, on), shade(look.hair, 0.85 + 0.3 * math.noise(d.X * 9, d.Y * 9, d.Z * 9))
    end)
    local count = 40
    for i = 0, count - 1 do
        local y = 1 - i / count * 0.95
        local a = i * 2.39996
        local flat = math.sqrt(1 - y * y)
        local d = V(math.cos(a) * flat, y, math.sin(a) * flat)
        if y > 0.42 - 0.5 * smooth(-0.5, 0.2, d.Z) then
            local start = headPoint(d)
            local long = 0.3 + 0.08 * math.sin(i * 4.1)
            tube(hair, 14, 9, function(t)
                return start + d * (long * 0.85 * math.sin(math.clamp(t, 0, 1) * 1.7)) + V(0.03 * math.sin(i + t * 5), 0.05 * t - 0.2 * t * t * (1.1 - y * 0.5), 0.02 * math.cos(i * 2 + t * 5))
            end, function(t)
                return if t >= 1 then 0.004 else 0.058 * (1 - 0.13 * math.sin(t * 19)) * math.min(1, math.sqrt((1 - t) * 6))
            end, function(t)
                return look.hair:Lerp(look.locks, smooth(0.45, 0.62, t))
            end)
        end
    end
    table.insert(hair.blobs, { cf = CFrame.new(0, 0.3, 0.06), size = V(0.76, 0.36, 0.84), color = look.hair })
    table.insert(hair.blobs, { cf = CFrame.new(0, 0.46, 0.04), size = V(0.6, 0.2, 0.66), color = look.locks })
    return hair
end

-- Distance du tissu de la capuche a son axe, dans la direction (x, y), a la profondeur z
local function hoodRadius(x, y, z)
    local low, high = 0, 2
    for _ = 1, 14 do
        local middle = (low + high) / 2
        local _, depth = hoodAt(x, y, middle)
        if depth > z then
            low = middle
        else
            high = middle
        end
    end
    return (hoodAt(x, y, low))
end

-- Deux lignes claires sur le dessus de la capuche, de l'ourlet jusque derriere
local function hoodLines(hood, color)
    for side = -1, 1, 2 do
        tube(hood, 40, 6, function(t)
            local depth = 1.9 - 1.5 * t
            local low, high = 0, math.pi / 2 -- angle depuis le haut ou le tissu est a 0.13 du milieu
            for _ = 1, 16 do
                local a = (low + high) / 2
                if math.sin(a) * hoodAt(math.sin(a), math.cos(a), depth) < 0.07 + 0.07 * smooth(1.2, 1.9, depth) + 0.07 * smooth(1, 0.7, depth) then
                    low = a
                else
                    high = a
                end
            end
            local radius, z = hoodAt(math.sin(low), math.cos(low), depth)
            return V(side * math.sin(low) * radius, math.cos(low) * radius + 0.002, z)
        end, function()
            return 0.011
        end, function()
            return color
        end)
    end
end

local function buildGear(look)
    local gear = newMesh("Gear", "head", Enum.Material.SmoothPlastic)
    if look.gear == "crown" then
        -- couronne a pointes inegales, blanche, contours noirs comme au feutre
        local POINTS = { 0.3, 0.22, 0.34, 0.2, 0.28, 0.24, 0.32, 0.19, 0.27 }
        local n = #POINTS
        local function at(u, k) -- u : tour complet de 0 a 1 ; k : hauteur de 0 a 1
            local s = (u % 1) * n
            local tip = 1 - math.abs(s % 1 - 0.5) * 2
            local y = 0.25 + k * (0.1 + POINTS[1 + math.floor(s) % n] * tip)
            local a, r = u * TAU, 0.46 + 0.12 * (y - 0.25)
            return V(math.cos(a) * r, y, math.sin(a) * r * 1.1 - 0.03)
        end
        local steps = n * 10
        for _, inner in { 1, 0.95 } do
            local first = #gear.verts + 1
            for row = 0, 4 do
                for s = 0, steps - 1 do
                    local p = at(s / steps, row / 4)
                    table.insert(gear.verts, V(p.X * inner, p.Y, p.Z * inner))
                    table.insert(gear.colors, shade(look.gearColor, if inner == 1 then 1 else 0.78))
                end
            end
            stitch(gear, first, 5, steps)
        end
        for _, line in { { 1, 0.017 }, { 0.06, 0.017 }, { 0.3, 0.009 } } do
            tube(gear, steps + 1, 6, function(t)
                return at(t, line[1]) * 1.004
            end, function()
                return line[2]
            end, function()
                return look.gearTip
            end)
        end
        table.insert(gear.blobs, { cf = CFrame.new(0, 0.34, 0.02), size = V(0.96, 0.16, 0.94), color = look.gearColor })
        return gear
    end
    for side = -1, 1, 2 do
        if look.gear == "horns" then
            -- cornes annelees, courbees vers l'interieur
            tube(gear, 26, 14, function(t)
                return V(side * (0.25 + 0.2 * math.sin(t * 2.3)), 0.3 + 0.44 * t, -0.08 - 0.1 * math.sin(t * 1.6))
            end, function(t)
                return 0.088 * (1 - t) ^ 0.75 + 0.002 + 0.006 * math.sin(t * 44) * (1 - t)
            end, function(t)
                return look.gearColor:Lerp(look.gearTip, smooth(0.35, 0.95, t))
            end)
            table.insert(gear.blobs, { cf = CFrame.new(side * 0.42, 0.56, -0.15) * CFrame.Angles(0, 0, -side * 0.2), size = V(0.11, 0.4, 0.11), color = look.gearColor })
        elseif look.gear == "ears" then
            -- oreilles de renard : pointe sombre, creux clair devant
            local base = V(side * 0.27, 0.3, -0.06)
            local first = #gear.verts + 1
            local rows, seg = 14, 20
            for r = 0, rows - 1 do
                local t = r / (rows - 1)
                local k = (1 - t) ^ 0.8
                for s = 0, seg - 1 do
                    local a = s / seg * TAU
                    local front = math.max(0, -math.sin(a))
                    local p = V(math.cos(a) * 0.15 * k, t * 0.4, math.sin(a) * 0.085 * k + 0.07 * front ^ 2 * k)
                    table.insert(gear.verts, base + CFrame.Angles(-0.1, -side * 0.25, -side * 0.28) * p)
                    local inner = smooth(0.55, 0.75, front) * smooth(0.85, 0.7, t)
                    table.insert(gear.colors, look.gearColor:Lerp(look.gearTip, smooth(0.6, 0.72, t)):Lerp(look.accent, inner))
                end
            end
            stitch(gear, first, rows, seg)
            table.insert(gear.blobs, { cf = CFrame.new(side * 0.32, 0.5, -0.06) * CFrame.Angles(0, 0, -side * 0.28), size = V(0.2, 0.36, 0.12), color = look.gearColor })
        else -- lunettes d'aviateur relevees sur la capuche
            local at = CFrame.new(side * 0.145, 0.385, -0.5) * CFrame.Angles(0.3, -side * 0.22, 0)
            local function ring(radius, thick, depth, color)
                tube(gear, 33, 10, function(t)
                    return at * V(math.cos(t * TAU) * radius, math.sin(t * TAU) * radius, depth)
                end, function()
                    return thick
                end, function()
                    return color
                end)
            end
            ring(0.118, 0.032, 0, look.gearColor)
            ring(0.122, 0.018, 0.035, shade(look.gearColor, 0.5))
            local first = #gear.verts + 1 -- verre bombe, avec un reflet
            for r = 0, 6 do
                local k = math.max(0.02, r / 6)
                for s = 0, 23 do
                    local a = s / 24 * TAU
                    local x, y = math.cos(a) * k, math.sin(a) * k
                    table.insert(gear.verts, at * V(x * 0.112, y * 0.112, -0.028 * (1 - k * k)))
                    local shine = smooth(0.16, 0.06, math.abs(x + y * 0.6 - 0.15))
                    table.insert(gear.colors, shade(look.gearTip, 0.75 + 0.3 * y):Lerp(C(240, 252, 255), 0.75 * shine))
                end
            end
            stitch(gear, first, 7, 24)
            table.insert(gear.blobs, { cf = at, size = V(0.28, 0.28, 0.08), color = look.gearColor })
        end
    end
    if look.gear == "goggles" then -- pont et sangle autour de la capuche
        tube(gear, 5, 8, function(t)
            return V(-0.05 + 0.1 * t, 0.395, -0.525)
        end, function()
            return 0.02
        end, function()
            return look.gearColor
        end)
        local first = #gear.verts + 1
        for i = 0, 40 do
            -- la sangle suit la capuche : a chaque profondeur z, le point du tissu a la hauteur voulue
            local u = math.abs(i / 20 - 1) -- 1 pres des verres, 0 derriere la tete
            local z = -0.4 + 0.8 * math.sin((1 - u) * math.pi / 2)
            local y = 0.34 - 0.18 * smooth(-0.35, 0.3, z)
            local x = 0
            for k = 0, 60 do
                local b = k / 60 * math.pi / 2
                local r = hoodRadius(math.cos(b), math.sin(b), z)
                if r * math.sin(b) <= y then
                    x = r * math.cos(b)
                end
            end
            local p = V(if i < 20 then x else -x, y, if u < 0.02 then 0.44 else z)
            local out = V(p.X, 0.12, p.Z * 0.9).Unit
            for _, c in { { 0.055, -0.03 }, { 0.055, 0.022 }, { -0.055, 0.03 }, { -0.055, -0.03 } } do
                table.insert(gear.verts, p + V(0, c[1], 0) + out * c[2])
                table.insert(gear.colors, shade(look.strap, if c[2] > 0 then 1.15 else 0.7))
            end
        end
        stitch(gear, first, 41, 4)
    end
    return gear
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
        if look.paint and mesh.material == M.Fabric and mesh.name ~= "Mask" then
            for i, color in mesh.colors do
                mesh.colors[i] = look.paint(mesh.verts[i], color, mesh.name)
            end
            for _, b in mesh.blobs do
                b.color = look.paint(b.cf.Position, b.color, mesh.name)
            end
        end
        if look.aura and mesh.name ~= "Gear" and mesh.name ~= "Face" then -- corps de lumiere : presque plus d'ombres
            for i, color in mesh.colors do
                local light = math.max(0.8, (color.R + color.G + color.B) / 3)
                mesh.colors[i] = C(196, 220, 244):Lerp(C(255, 255, 255), smooth(0.8, 0.9, light))
            end
        end
        mesh.material = look.material or mesh.material
        table.insert(pieces, mesh)
        return mesh
    end

    -- force des plis : au repos, et autour d'une articulation
    local function near(...)
        local spots = { ... }
        return function(y)
            local k = 0.35
            for _, spot in spots do
                k += math.exp(-((y - spot) / 0.24) ^ 2)
            end
            return math.min(1, k)
        end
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
        local color = if p.Y < -0.13 and not cartoon then look.topDark else look.top
        if look.accent and not look.plain then
            -- empiecement fonce aux epaules, lisere de couleur
            if p.Y > 1.3 then
                return look.yoke
            elseif p.Y > 1.25 then
                return look.accent
            end
        end
        if not cartoon and math.abs(p.X) < 0.022 and math.sin(a) < 0 then
            color = look.topDark -- fermeture eclair
        end
        -- poche kangourou
        if not cartoon and not look.vest and math.sin(a) < -0.3 and p.Y > 0.1 and p.Y < 0.5 and math.abs(math.abs(p.X) - (0.42 - p.Y * 0.3)) < 0.025 then
            color = shade(color, 0.7)
        end
        return color
    end

    local pelvis = newMesh("Pelvis", "root", M.Fabric)
    loft(pelvis, { { 0.3, 0.4, 0.27 }, { 0.1, 0.48, 0.33, 0, 0.02 }, { -0.14, 0.55, 0.37, 0, 0.04 }, { -0.34, 0.42, 0.3, 0, 0.02 } }, { seg = 40, folds = 0.03, crease = near(-0.2), color = denim() })
    add(pelvis)

    local chest = newMesh("Chest", "spine", M.Fabric)
    local torso = {
        { 1.63, 0.2, 0.2, 0, 0.03 }, { 1.53, 0.4, 0.26, 0, 0.03 }, { 1.4, 0.58, 0.31, 0, 0.02 }, { 1.1, 0.635, 0.38 },
        { 0.75, 0.6, 0.385, 0, -0.01 }, { 0.35, 0.56, 0.37, 0, -0.01 }, { 0, 0.595, 0.415 }, { -0.14, 0.58, 0.41, 0, 0.01 }, { -0.3, 0.57, 0.405, 0, 0.02 },
    }
    if cartoon then
        torso = {
            { 1.58, 0.24, 0.24, 0, 0.03 }, { 1.47, 0.46, 0.34, 0, 0.03 }, { 1.3, 0.56, 0.4, 0, 0.02 }, { 1, 0.6, 0.43 }, { 0.55, 0.585, 0.43 },
            { 0.15, 0.575, 0.43 }, { -0.2, 0.585, 0.44 }, { -0.5, 0.57, 0.43, 0, 0.01 },
        }
    end
    loft(chest, torso, { seg = if cartoon then 76 else 48, sub = if cartoon then 10 else 9, square = if cartoon then 0.8 else 0.86, folds = if cartoon then 0.015 else 0.035, crease = near(0.1, 1.25), rib = function(y)
        return not cartoon and y < -0.1
    end, wide = look.topWide, color = top })
    if not look.vest then
        -- col bas, sous la capuche
        loft(chest, { { 1.66, 0.4, 0.38, 0, 0.02 }, { 1.6, 0.47, 0.44, 0, 0.02 }, { 1.48, 0.5, 0.465, 0, 0.02 }, { 1.38, 0.47, 0.44, 0, 0.02 } }, {
            fixed = true, seg = 48, sub = 4, folds = 0.02, color = function()
                return shade(look.top, 1.25)
            end,
        })
    end
    local wide = girth * (look.topWide or 1)
    -- point du buste dans la direction a (-pi/2 = devant), a la hauteur y, decolle de "out"
    local function spot(a, y, out)
        for i = 1, #torso - 1 do
            local p, q = torso[i], torso[i + 1]
            if y <= p[1] and y >= q[1] then
                local k = (p[1] - y) / (p[1] - q[1])
                local ca, sa = math.cos(a), math.sin(a)
                local function size(n)
                    return (p[n] + (q[n] - p[n]) * k) * wide + (out or 0)
                end
                return V(math.sign(ca) * math.abs(ca) ^ 0.8 * size(2), y, math.sign(sa) * math.abs(sa) ^ 0.8 * size(3) + 0.02)
            end
        end
        return V(0, y, 0)
    end
    -- le point du buste a la position x (front : -1 devant, 1 derriere)
    local function belly(x, y, front, out)
        local low, high = 0, math.pi / 2
        for _ = 1, 16 do
            local a = (low + high) / 2
            if spot(a, y, out).X > math.abs(x) then
                low = a
            else
                high = a
            end
        end
        local p = spot(low, y, out)
        return V(if x < 0 then -p.X else p.X, y, front * p.Z)
    end
    local function plain(color)
        return function()
            return color
        end
    end
    -- bande plate qui suit des points { position, vers l'exterieur }
    local function band(mesh, points, high, thick, color)
        local first = #mesh.verts + 1
        for i, p in points do
            local along = (points[math.min(#points, i + 1)][1] - points[math.max(1, i - 1)][1]).Unit
            local up = p[2]:Cross(along).Unit
            for _, c in { { -0.9, 0 }, { -1, 0.6 }, { -0.8, 1 }, { 0.8, 1 }, { 1, 0.6 }, { 0.9, 0 } } do
                table.insert(mesh.verts, p[1] + up * c[1] * high + p[2] * c[2] * thick)
                table.insert(mesh.colors, shade(color, if math.abs(c[1]) > 0.85 then 0.75 else 1.1))
            end
        end
        stitch(mesh, first, #points, 6)
    end
    -- petite boite arrondie, face vers -Z
    local function box(mesh, cf, w, h, d, color)
        loft(mesh, { { h, w * 0.9, d * 0.7 }, { h * 0.85, w, d }, { -h * 0.85, w, d }, { -h, w * 0.9, d * 0.7 } }, { fixed = true, seg = 16, sub = 2, square = 0.35, cf = cf, color = plain(color) })
    end
    if cartoon then
        local light = look.line or look.accent
        add(chest)
        local details = newMesh("Details", "spine", M.SmoothPlastic)
        -- lisere clair en travers de la poitrine et du dos, fermeture eclair
        for front = -1, 1, 2 do
            tube(details, 30, 6, function(t)
                return belly(-0.52 * wide + 1.04 * wide * t, 1.12, front, 0.004)
            end, plain(0.014), plain(light))
        end
        for i = 0, 15 do
            box(details, CFrame.new(belly(0.03 * (i % 2) - 0.015, 1.3 - i * 0.105, -1, 0.008)), 0.014, 0.035, 0.014, light)
        end
        if look.line then -- motif reflechissant dans le dos : trois traits de vitesse
            for i = 0, 2 do
                tube(details, 12, 6, function(t)
                    return belly(-0.3 + i * 0.2 + 0.2 * t, 0.62 + 0.3 * t, 1, 0.006)
                end, plain(0.03), plain(C(236, 238, 244)))
            end
        end
        add(details)

        -- harnais : deux bretelles, une ceinture a pochettes, puis la ceinture tressee en bas
        local strap = newMesh("Strap", "spine", M.SmoothPlastic)
        for side = -1, 1, 2 do
            local points = {}
            for i = 0, 10 do
                local y = 0.42 + 0.98 * i / 10
                table.insert(points, { belly(side * 0.33, y, -1), V(0, 0.15 * smooth(1.1, 1.4, y), -1).Unit })
            end
            for i = 1, 5 do -- par-dessus l'epaule
                local a = i / 6 * math.pi
                table.insert(points, { V(side * 0.33, 1.43 + 0.1 * math.sin(a), 0.02 - 0.34 * math.cos(a)), V(0, math.sin(a), -math.cos(a)).Unit })
            end
            for i = 10, 0, -1 do
                table.insert(points, { belly(side * 0.33, 0.42 + 0.98 * i / 10, 1), V(0, 0.15, 1).Unit })
            end
            band(strap, points, 0.055, 0.045, look.strap)
            box(strap, CFrame.new(belly(side * 0.33, 0.4, -1, 0.1)), 0.13, 0.15, 0.085, look.strap)
            box(strap, CFrame.new(belly(side * 0.33, 0.5, -1, 0.14)), 0.135, 0.06, 0.065, shade(look.strap, 1.3))
            box(strap, CFrame.new(belly(side * 0.33, 1.16, -1, 0.05)), 0.07, 0.03, 0.025, C(150, 154, 166))
        end
        local around = 64
        local belt = {}
        for i = 0, around do
            local p = spot(-i / around * TAU, 0.42)
            table.insert(belt, { p, V(p.X, 0, p.Z * 1.4).Unit })
        end
        band(strap, belt, 0.055, 0.05, shade(look.strap, 1.15))
        box(strap, CFrame.new(belly(0, 0.42, -1, 0.05)), 0.1, 0.07, 0.035, C(190, 194, 206))
        box(strap, CFrame.new(belly(0, 0.42, -1, 0.07)), 0.06, 0.04, 0.03, look.lace or look.accent)
        box(strap, CFrame.new(belly(0.33, 0.86, -1, 0.06)), 0.045, 0.06, 0.03, look.lace or look.accent)
        table.insert(strap.blobs, { cf = CFrame.new(0, 0.42, 0), size = V(1.32, 0.2, 1), color = look.strap })
        add(strap)

        local braid = newMesh("Belt", "spine", M.Fabric)
        local first, turns, ring = #braid.verts + 1, 132, 10
        for i = 0, turns do
            local a = -i / turns * TAU
            local p = spot(a, -0.42, 0.02)
            local out = V(p.X, 0, p.Z * 1.4).Unit
            for k = 0, ring - 1 do
                local b = k / ring * TAU
                local knot = math.abs(math.sin(i / turns * math.pi * 33 + (if math.sin(b) > 0 then b else -b) * 0.8)) -- chevrons
                local size = 0.075 + 0.025 * knot
                table.insert(braid.verts, p + out * math.cos(b) * size + V(0, math.sin(b) * size * 1.45, 0))
                table.insert(braid.colors, shade(look.trim or look.strap, 0.6 + 0.65 * knot))
            end
        end
        stitch(braid, first, turns + 1, ring)
        table.insert(braid.blobs, { cf = CFrame.new(0, -0.42, 0), size = V(1.34, 0.26, 1.06), color = look.trim or look.strap })
        add(braid)

        -- sangle de hanche : elle pend en biais sur le bassin, avec deux boucles claires
        local hips = newMesh("HipStrap", "root", M.SmoothPlastic)
        local points = {}
        local function hip(a)
            return V(math.cos(a) * 0.72 * girth, -0.06 - 0.2 * math.max(0, -math.sin(a)) ^ 2, math.sin(a) * 0.53)
        end
        for i = 0, around do
            local p = hip(-i / around * TAU)
            table.insert(points, { p, V(p.X, 0, p.Z * 1.6).Unit })
        end
        band(hips, points, 0.055, 0.045, look.strap)
        for side = -1, 1, 2 do
            local p = hip(-math.pi / 2 + side * 0.72)
            box(hips, CFrame.new(p + V(0, 0, -0.03)) * CFrame.Angles(0, -side * 0.35, side * 0.12), 0.06, 0.08, 0.035, C(210, 213, 222))
        end
        table.insert(hips.blobs, { cf = CFrame.new(0, -0.04, 0), size = V(1.46, 0.14, 0.98), color = look.strap })
        add(hips)
    else
        add(chest)
    end

    local neck = newMesh("Neck", "spine", M.SmoothPlastic)
    loft(neck, { { 1.95, 0.17, 0.18, 0, 0.03 }, { 1.72, 0.165, 0.17, 0, 0.04 }, { 1.55, 0.22, 0.2, 0, 0.04 } }, { color = function()
        return shade(look.skin, 0.9)
    end })
    add(neck)
    add(buildHead(look))
    if cartoon then
        add(buildFace(look))
    end
    if not look.cap then
        add(buildMask(look))
        if look.locks then
            add(buildLocks(look))
        elseif look.hood then
            local hood = if cartoon then buildCartoonHood(look) else buildHood(look)
            if cartoon and (look.line or look.accent) then
                hoodLines(hood, look.line or look.accent)
            end
            add(hood)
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

    if look.gear then
        add(buildGear(look))
    end

    for side = -1, 1, 2 do
        local tag = if side > 0 then "R" else "L"
        local function stripe(a)
            -- deux bandes le long de la manche
            local out = math.cos(a) * side
            return look.accent and not look.plain and out > 0.8 and out < 0.97
        end
        local function sleeve(t, a, p)
            if t < 0.88 and stripe(a) then
                return look.accent
            end
            return if t > 0.9 and not cartoon then look.topDark else look.top
        end
        local puffy = cartoon -- manches amples
        local upper = newMesh("UpperArm" .. tag, "arm" .. tag, M.Fabric)
        loft(upper, if puffy then { { 0.24, 0.12, 0.16, -side * 0.12 }, { 0.1, 0.24, 0.26, -side * 0.04 }, { -0.16, 0.31, 0.32 }, { -0.45, 0.315, 0.32 }, { -0.75, 0.275, 0.285 }, { -1, 0.235, 0.24 } } else { { 0.16, 0.13, 0.17, -side * 0.1 }, { 0.02, 0.215, 0.23, -side * 0.03 }, { -0.14, 0.225, 0.24 }, { -0.4, 0.205, 0.225 }, { -0.75, 0.18, 0.19 }, { -1, 0.17, 0.18 } }, { folds = if cartoon then 0.015 else 0.055, crease = if cartoon then nil else near(-0.1, -0.95), sub = 9, seg = 48, wide = look.topWide, color = function(t, a)
            if math.abs(t - 0.2) < 0.012 then
                return shade(look.top, 0.55) -- couture d'epaule
            end
            if look.line and math.abs(t - 0.56) < 0.014 then
                return look.line
            end
            return if stripe(a) then look.accent else look.top
        end })
        add(upper)
        local fore = newMesh("ForeArm" .. tag, "fore" .. tag, M.Fabric)
        loft(fore, if puffy then { { 0.1, 0.22, 0.23 }, { -0.2, 0.245, 0.25 }, { -0.5, 0.235, 0.24 }, { -0.8, 0.215, 0.22 }, { -0.95, 0.17, 0.18 } } else { { 0.06, 0.17, 0.18 }, { -0.2, 0.18, 0.185 }, { -0.5, 0.165, 0.17 }, { -0.74, 0.155, 0.16 }, { -0.81, 0.11, 0.115 }, { -0.9, 0.105, 0.11 } }, { folds = if cartoon then 0.02 else 0.055, crease = near(0, -0.68), rib = function(y)
            return not cartoon and y < -0.78
        end, sub = 9, seg = 48, wide = look.topWide, color = sleeve })
        if cartoon then -- poignet tresse, epais comme un bourrelet
            local first, turns, ring = #fore.verts + 1, 60, 10
            for i = 0, turns do
                local a = i / turns * TAU
                for k = 0, ring - 1 do
                    local b = k / ring * TAU
                    local knot = math.abs(math.sin(i / turns * math.pi * 15 + (if math.sin(b) > 0 then b else -b) * 0.8))
                    local size = 0.065 + 0.025 * knot
                    local out = (0.235 * (look.topWide or 1) + math.cos(b) * size)
                    table.insert(fore.verts, V(math.cos(a) * out, -0.8 + math.sin(b) * size * 1.7, math.sin(a) * out))
                    table.insert(fore.colors, shade(look.trim or look.strap, 0.6 + 0.65 * knot))
                end
            end
            stitch(fore, first, turns + 1, ring)
        end
        add(fore)

        -- main a demi fermee : paume, 4 doigts, pouce
        local hand = newMesh("Hand" .. tag, "hand" .. tag, M.SmoothPlastic)
        local function skin(t)
            return shade(look.skin, 1 - 0.12 * t)
        end
        -- gants : paume et debut des doigts
        local function glove(t)
            return look.glove or skin(t)
        end
        if cartoon then
            -- poing ferme de dessin anime : gros dos de main, doigts replies, pouce devant
            loft(hand, { { 0.07, 0.07, 0.08 }, { -0.03, 0.09, 0.11 }, { -0.14, 0.1, 0.135 }, { -0.23, 0.085, 0.13 } }, { fixed = true, seg = 20, sub = 4, square = 0.8, color = glove })
            for finger = 0, 3 do
                local z = -0.1 + finger * 0.066
                local r = if finger == 3 then 0.037 else 0.041
                -- phalange du dessus, puis bout replie contre la paume
                loft(hand, { { 0.06, r, r }, { -0.06, r, r } }, { fixed = true, seg = 10, sub = 3, cf = CFrame.new(-side * 0.025, -0.235, z) * CFrame.Angles(0, 0, side * (math.pi / 2 - 0.15)), color = glove })
                loft(hand, { { 0.045, r, r }, { -0.05, r, r } }, { fixed = true, seg = 10, sub = 3, cf = CFrame.new(-side * 0.1, -0.175, z) * CFrame.Angles(0, 0, -side * 0.15), color = glove })
            end
            loft(hand, { { 0.06, 0.042, 0.042 }, { 0, 0.045, 0.045 }, { -0.08, 0.038, 0.038 } }, { fixed = true, seg = 12, sub = 3, cf = CFrame.new(-side * 0.1, -0.1, -0.1) * CFrame.Angles(-0.9, 0, side * 0.2), color = glove })
        else
            loft(hand, { { 0.06, 0.06, 0.075 }, { -0.06, 0.06, 0.1 }, { -0.2, 0.06, 0.13 }, { -0.29, 0.05, 0.125 } }, { seg = 16, color = glove })
            for finger = 0, 3 do
                local z = -0.095 + finger * 0.062
                local base = CFrame.new(0, -0.3, z) * CFrame.Angles(0, 0, -side * 0.75)
                local long = if finger == 3 then 0.11 else 0.14
                loft(hand, { { 0.03, 0.03, 0.03 }, { -long, 0.028, 0.028 } }, { seg = 8, sub = 2, cf = base, color = glove })
                loft(hand, { { 0, 0.028, 0.028 }, { -long * 0.9, 0.022, 0.022 } }, { seg = 8, sub = 2, cf = base * CFrame.new(0, -long, 0) * CFrame.Angles(0, 0, -side * 1.1), color = glove })
            end
            loft(hand, { { 0.02, 0.038, 0.038 }, { -0.1, 0.034, 0.034 }, { -0.2, 0.025, 0.025 } }, {
                seg = 10, sub = 3, cf = CFrame.new(-side * 0.03, -0.09, -0.1) * CFrame.Angles(0.6, 0, -side * 0.35), color = glove,
            })
        end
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
        loft(thigh, if cartoon then { { 0.16, 0.25, 0.3, 0, 0.01 }, { -0.12, 0.32, 0.37, 0, 0.01 }, { -0.5, 0.345, 0.375 }, { -1, 0.345, 0.365 }, { -1.38, 0.335, 0.35 } } else { { 0.14, 0.24, 0.28, 0, 0.02 }, { -0.1, 0.3, 0.345, 0, 0.02 }, { -0.5, 0.27, 0.3 }, { -1, 0.215, 0.235 }, { -1.38, 0.2, 0.215 } }, { folds = if cartoon then 0.02 else 0.045, crease = near(0, -1.3), sub = 10, seg = 44, wide = look.pantsWide, color = denim(side) })
        if cartoon then
            -- poche plaquee devant, sacoche sur le cote de la hanche
            box(thigh, CFrame.new(side * 0.03, -0.98, -0.37 * look.pantsWide * girth), 0.2, 0.24, 0.035, shade(look.pants, 1.2))
            box(thigh, CFrame.new(side * 0.03, -0.8, -0.385 * look.pantsWide * girth), 0.21, 0.07, 0.04, shade(look.pants, 1.45))
            box(thigh, CFrame.new(side * 0.4 * look.pantsWide * girth, -0.42, 0) * CFrame.Angles(0, side * math.pi / 2, 0), 0.15, 0.27, 0.085, look.strap)
            box(thigh, CFrame.new(side * 0.42 * look.pantsWide * girth, -0.25, 0) * CFrame.Angles(0, side * math.pi / 2, 0), 0.16, 0.1, 0.09, shade(look.strap, 1.25))
        end
        add(thigh)
        local shin = newMesh("Shin" .. tag, "shin" .. tag, M.Fabric)
        loft(shin, if cartoon then { { 0.12, 0.32, 0.335 }, { -0.25, 0.335, 0.35, 0, 0.01 }, { -0.6, 0.34, 0.36, 0, 0.01 }, { -0.95, 0.35, 0.37, 0, 0.01 }, { -1.1, 0.355, 0.375 }, { -1.18, 0.33, 0.35 } } else { { 0.08, 0.185, 0.195, 0, -0.01 }, { -0.35, 0.205, 0.235, 0, 0.05 }, { -0.8, 0.17, 0.185, 0, 0.03 }, { -1.02, 0.17, 0.185, 0, 0.01 }, { -1.12, 0.125, 0.14 }, { -1.22, 0.12, 0.135 } }, { folds = if cartoon then 0.025 else 0.06, crease = near(0, -0.95), rib = function(y)
            return not cartoon and y < -1.08
        end, sub = 9, seg = 44, wide = look.pantsWide, color = denim(side) })
        add(shin)

        -- basket : tige, languette, semelle
        local foot = newMesh("Foot" .. tag, "foot" .. tag, M.Leather)
        local lie = CFrame.Angles(math.pi / 2, 0, 0) -- l'axe du volume va du talon vers la pointe
        loft(foot, if cartoon then { { 0.27, 0.13, 0.15, 0, 0 }, { 0.14, 0.16, 0.2, 0, -0.03 }, { -0.1, 0.17, 0.2, 0, -0.03 }, { -0.3, 0.185, 0.17, 0, 0 }, { -0.46, 0.18, 0.13, 0, 0.03 }, { -0.58, 0.14, 0.09, 0, 0.06 } } else { { 0.27, 0.12, 0.11, 0, 0.03 }, { 0.14, 0.15, 0.17, 0, 0 }, { -0.1, 0.16, 0.15, 0, 0.04 }, { -0.35, 0.175, 0.1, 0, 0.09 }, { -0.6, 0.13, 0.07, 0, 0.11 } }, {
            seg = 24, cf = CFrame.new(0, -0.1, 0) * lie, color = function(t, a)
                local lace = math.abs(t - 0.66) < 0.19 and math.abs(math.cos(a)) < 0.55 and math.sin(a) < 0 and math.round(t * 20) % 2 == 0
                return if lace then look.lace or look.sole elseif look.accent and not look.plain and (math.abs(math.cos(a)) > 0.6 and math.abs(t - 0.45 - math.cos(a) * 0.02) < 0.08 or t < 0.2) then look.accent else look.shoe
            end,
        })
        loft(foot, if cartoon then { { 0.31, 0.15, 0.1 }, { 0.1, 0.18, 0.11 }, { -0.35, 0.205, 0.1 }, { -0.5, 0.19, 0.095 }, { -0.6, 0.14, 0.085 }, { -0.64, 0.08, 0.07 } } else { { 0.3, 0.13, 0.04 }, { 0.1, 0.16, 0.05 }, { -0.35, 0.19, 0.045 }, { -0.64, 0.13, 0.035, 0, -0.02 } }, { seg = 32, sub = 8, square = 0.8, cf = CFrame.new(0, if cartoon then -0.2 else -0.265, 0) * lie, color = function(t, a)
            return if cartoon and math.abs(math.sin(a) + 0.12) < 0.1 then shade(look.sole, 0.72) else look.sole
        end })
        loft(foot, { { 0.1, 0.13, 0.14 }, { -0.12, 0.14, 0.16 } }, { seg = 16, sub = 2, color = function()
            return shade(look.shoe, 0.7)
        end })
        if look.shoeSize then -- grosses baskets : agrandies autour de la semelle
            local k = look.shoeSize
            for i, v in foot.verts do
                foot.verts[i] = V(v.X * k, (v.Y + 0.31) * (0.5 + k / 2) - 0.31, v.Z * k * 0.8)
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
        local piece = newMesh("Cape" .. band, "cape" .. band, style.material or Enum.Material.Fabric)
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
        if style.glow then -- ruban lumineux sur les deux bords, et en bas
            local ribbon = newMesh("CapeGlow" .. band, "cape" .. band, Enum.Material.Neon)
            local function ring(points)
                for _, p in points do
                    table.insert(ribbon.verts, p)
                    table.insert(ribbon.colors, style.glow)
                end
            end
            local function at(u, r) -- point du tissu, dans le repere de la bande
                local t = r / rows
                local wave = math.cos(u * 15 + 0.9 * math.sin(u * 4 + 1) + 0.5 * t)
                return V(u * (0.74 + 0.46 * t ^ 0.8), -t * Body.CAPE_LENGTH, (0.025 + 0.085 * t) * wave - 0.1 * u * u * (1 - t) ^ 2 - 0.015) + drop
            end
            local top, thick = (band - 1) * sub, V(0, 0, 0.05)
            for side = -1, 1, 2 do
                for r = top, top + sub do
                    local under = if band < bands and r == top + sub then V(0, -0.09, 0) else Vector3.zero -- passe sous la bande suivante
                    local p = at(side, r) + under
                    local right, left = p + V(if side > 0 then 0.05 else 0.13, 0, 0), p - V(if side > 0 then 0.13 else 0.05, 0, 0)
                    ring({ right + thick, left + thick, left - thick, right - thick })
                end
                stitch(ribbon, #ribbon.verts - (sub + 1) * 4 + 1, sub + 1, 4)
            end
            if band == bands then
                for s = 0, columns do
                    local p = at(s / columns * 2 - 1, rows)
                    local high, low = p + V(0, 0.13, 0), p - V(0, 0.05, 0)
                    ring({ high + thick, low + thick, low - thick, high - thick })
                end
                stitch(ribbon, #ribbon.verts - (columns + 1) * 4 + 1, columns + 1, 4)
            end
            computeNormals(ribbon)
            for side = -1, 1, 2 do
                local p = at(side, top + sub / 2)
                table.insert(ribbon.blobs, { cf = CFrame.new(p), size = V(0.18, 0.3, 0.14), color = style.glow })
            end
            table.insert(pieces, ribbon)
        end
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

return Body
