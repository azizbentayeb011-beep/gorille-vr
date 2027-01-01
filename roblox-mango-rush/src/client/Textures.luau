--[[
    COIN RUNNER - textures de salissures
    Dessine au lancement des images repetables (blanches + transparence) que le
    decor teinte. Si Roblox refuse de creer des images, le jeu s'en passe.
]]
local AssetService = game:GetService("AssetService")

local Textures = {}
local SIZE = 256

-- Bruit qui se raccorde bord a bord
local function noise(rng, cellsX, cellsY)
    local grid = {}
    for i = 1, cellsX * cellsY do
        grid[i] = rng:NextNumber()
    end
    return function(x, y)
        local u, v = x / SIZE * cellsX, y / SIZE * cellsY
        local i, j = math.floor(u), math.floor(v)
        local fu, fv = u - i, v - j
        fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
        local i2, j2 = (i + 1) % cellsX, (j + 1) % cellsY
        local a, b = grid[j * cellsX + i + 1], grid[j * cellsX + i2 + 1]
        local c, d = grid[j2 * cellsX + i + 1], grid[j2 * cellsX + i2 + 1]
        return (a + (b - a) * fu) * (1 - fv) + (c + (d - c) * fu) * fv
    end
end

local function step(a, b, x)
    return math.clamp((x - a) / (b - a), 0, 1)
end

local PAINT = {
    -- taches
    stains = function(rng)
        local a, b, c, d = noise(rng, 4, 4), noise(rng, 11, 11), noise(rng, 32, 32), noise(rng, 110, 110)
        return function(x, y)
            local n = a(x, y) * 0.5 + b(x, y) * 0.3 + c(x, y) * 0.2
            return 0.75 * step(0.44, 0.72, n) + 0.3 * step(0.6, 1, d(x, y))
        end
    end,
    -- coulures de pluie
    streaks = function(rng)
        local a, b, c = noise(rng, 48, 2), noise(rng, 110, 5), noise(rng, 6, 6)
        return function(x, y)
            return step(0.45, 0.95, a(x, y) * 0.55 + b(x, y) * 0.45) * (0.35 + 0.65 * c(x, y))
        end
    end,
    -- fissures
    cracks = function(rng)
        local marks = {}
        for _ = 1, 7 do
            local x, y, angle = rng:NextNumber() * SIZE, rng:NextNumber() * SIZE, rng:NextNumber() * 6.28
            for _ = 1, 150 do
                angle += (rng:NextNumber() - 0.5) * 0.9
                x, y = (x + math.cos(angle)) % SIZE, (y + math.sin(angle)) % SIZE
                local index = math.floor(y) * SIZE + math.floor(x)
                marks[index] = 0.85
                marks[index + 1] = math.max(marks[index + 1] or 0, 0.35)
            end
        end
        return function(x, y)
            return marks[y * SIZE + x] or 0
        end
    end,
}

function Textures.load()
    local images = {}
    for name, paint in PAINT do
        local ok, err = pcall(function()
            local image = AssetService:CreateEditableImage({ Size = Vector2.new(SIZE, SIZE) })
            assert(image, "memoire insuffisante")
            local alpha = paint(Random.new(#name * 31))
            local pixels = buffer.create(SIZE * SIZE * 4)
            for y = 0, SIZE - 1 do
                for x = 0, SIZE - 1 do
                    local value = math.floor(math.clamp(alpha(x, y), 0, 1) * 255)
                    buffer.writeu32(pixels, (y * SIZE + x) * 4, 0xFFFFFF + value * 0x1000000)
                end
            end
            image:WritePixelsBuffer(Vector2.zero, Vector2.new(SIZE, SIZE), pixels)
            images[name] = Content.fromObject(image)
        end)
        if not ok then
            warn("[CoinRunner] Texture " .. name .. " indisponible : " .. tostring(err))
        end
    end
    return images
end

return Textures
