--!native
--[[
    COIN RUNNER - images de la boutique
    Dessine chaque cape et chaque skin dans une petite image, a partir des memes
    maillages que le personnage. Si Roblox refuse, la carte garde son degrade.
]]
local AssetService = game:GetService("AssetService")
local Body = require(script.Parent:WaitForChild("Body"))
local Human = require(script.Parent:WaitForChild("Human"))
local Looks = require(script.Parent:WaitForChild("Looks"))

local Preview = {}

local W, H = 132, 144
local LIGHT = Vector3.new(0.45, 0.7, 0.55).Unit -- vu de la camera
local done, queue, busy = {}, {}, false

-- Dessine les morceaux dans un tampon de couleurs. view : du monde vers la camera.
local function draw(pieces, bones, view, zoom, look)
    local colors, depths = buffer.create(W * H * 4), buffer.create(W * H * 4)
    for i = 0, W * H - 1 do
        buffer.writef32(depths, i * 4, -1e9)
    end
    for _, piece in pieces do
        local cf = view * bones[piece.bone]
        local size = if piece.bone == "head" then look.headSize or 1 else 1
        local long = look.long and look.long[(piece.bone:gsub("[LR]$", ""))] or 1
        local xs, ys, zs, tones = {}, {}, {}, {}
        for i, v in piece.verts do
            local p = cf * (Vector3.new(v.X, v.Y * long, v.Z) * size)
            xs[i], ys[i], zs[i] = W / 2 + p.X * zoom, H / 2 - p.Y * zoom, p.Z
            local n = cf:VectorToWorldSpace(piece.normals[i])
            tones[i] = 0.62 + 0.55 * math.max(0, n:Dot(LIGHT)) + 0.16 * math.max(0, 1 - math.abs(n.Z)) ^ 2
        end
        for k, t in piece.tris do
            if k % 6000 == 0 then
                task.wait() -- ne bloque pas le jeu
            end
            local a, b, c = t[1], t[2], t[3]
            local ax, ay, bx, by, cx, cy = xs[a], ys[a], xs[b], ys[b], xs[c], ys[c]
            local x0, x1 = math.max(0, math.ceil(math.min(ax, bx, cx) - 0.5)), math.min(W - 1, math.floor(math.max(ax, bx, cx) - 0.5))
            local y0, y1 = math.max(0, math.ceil(math.min(ay, by, cy) - 0.5)), math.min(H - 1, math.floor(math.max(ay, by, cy) - 0.5))
            local area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            if x0 > x1 or y0 > y1 or area == 0 then
                continue
            end
            for y = y0, y1 do
                for x = x0, x1 do
                    local px, py = x + 0.5, y + 0.5
                    local u = ((bx - px) * (cy - py) - (by - py) * (cx - px)) / area
                    local v = ((cx - px) * (ay - py) - (cy - py) * (ax - px)) / area
                    local w = 1 - u - v
                    if u >= 0 and v >= 0 and w >= 0 then
                        local z, at = zs[a] * u + zs[b] * v + zs[c] * w, (y * W + x) * 4
                        if z > buffer.readf32(depths, at) then
                            buffer.writef32(depths, at, z)
                            local tone = (tones[a] * u + tones[b] * v + tones[c] * w) * 255
                            local color = piece.colors[a]
                            buffer.writeu8(colors, at, math.clamp(color.R * tone, 0, 255))
                            buffer.writeu8(colors, at + 1, math.clamp(color.G * tone, 0, 255))
                            buffer.writeu8(colors, at + 2, math.clamp(color.B * tone, 0, 255))
                            buffer.writeu8(colors, at + 3, 255)
                        end
                    end
                end
            end
        end
    end
    -- contour noir de dessin anime
    local result = buffer.create(W * H * 4)
    buffer.copy(result, 0, colors)
    for y = 0, H - 1 do
        for x = 0, W - 1 do
            local at = (y * W + x) * 4
            if buffer.readu8(colors, at + 3) == 0 then
                for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
                    local nx, ny = x + d[1], y + d[2]
                    if nx >= 0 and nx < W and ny >= 0 and ny < H and buffer.readu8(colors, (ny * W + nx) * 4 + 3) > 0 then
                        buffer.writeu32(result, at, 0xFF140A0E)
                        break
                    end
                end
            end
        end
    end
    return result
end

local function make(kind, id)
    local cape = kind == "Cape"
    local look = if cape then Looks.skins.ninja else Looks.skins[id]
    local pieces = Body.build(look)
    task.wait()
    if cape then
        for _, piece in Body.buildCape(Looks.capes[id]) do
            table.insert(pieces, piece)
        end
    end
    local bones = Human.still(look, cape)
    -- skin : de trois quarts devant, cadre sur le buste ; cape : de dos, en entier
    local turn, middle, zoom = if cape then -0.5 else math.pi + 0.42, if cape then 3.1 else 3.43, if cape then 28.3 else 31.9
    if look.gear or look.locks then -- cornes, oreilles... : un peu plus loin
        middle, zoom = 3.61, 28.5
    end
    local view = CFrame.Angles(0.07, turn, 0) * CFrame.new(0, -middle, 0)
    local pixels = draw(pieces, bones, view, zoom, look)
    local image = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
    assert(image, "memoire insuffisante")
    image:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), pixels)
    return Content.fromObject(image)
end

local function fill(card, image)
    card.picture.ImageContent = image
    card.picture.Visible, card.swatch.Visible = true, false
end

-- Remplit la carte (picture, swatch) des que le dessin est pret (un seul a la fois)
function Preview.show(card, kind, id)
    if card.asked then
        return
    end
    card.asked = true
    if done[id] then
        fill(card, done[id])
        return
    end
    table.insert(queue, { card = card, kind = kind, id = id })
    if busy then
        return
    end
    busy = true
    task.spawn(function()
        while #queue > 0 do
            local job = table.remove(queue, 1)
            local ok, result = true, done[job.id]
            if not result then
                ok, result = pcall(make, job.kind, job.id)
            end
            if ok then
                done[job.id] = result
                fill(job.card, result)
            else
                warn("[CoinRunner] Image de boutique indisponible : " .. tostring(result))
                table.clear(queue)
            end
            task.wait(0.05)
        end
        busy = false
    end)
end

return Preview
