-- The island of a book. It depends on title and author only, so a book keeps its coast for ever.
-- Everything here is in units of the island itself: the land area is always 1, and the map decides how large that is.
local bit = require("bit")
local ffi = require("ffi")
local Contour = require("portolan/contour")
local Dice = require("portolan/dice")
local floor, max, min, sqrt, sin, cos, pi = math.floor, math.max, math.min, math.sqrt, math.sin, math.cos, math.pi

local Isle = { LANDSCAPES = 7 }

local SIDE, REACH = 76, 1.55 -- the island is found on a grid of SIDE x SIDE points from -REACH to REACH
local CRUMB = 0.012          -- smaller pieces than this share of the island are left out
local WIDEST, TALLEST = 2.1, 1.9
local SHORTEST_WAY = 0.75

-- Above zero is land: a round hill, stretched, turned and roughened.
local function terrain(roll)
    local noise = Dice.noise(roll)
    local turn, long, wild = (roll() - 0.5) * 1.5, 1.02 + roll() * 0.26, 1.9 + roll() * 1.1
    local c, s = cos(turn), sin(turn)
    local step = 2 * REACH / (SIDE - 1)
    local grid = ffi.new("double[?]", SIDE * SIDE, -1)
    for i = 0, SIDE * SIDE - 1 do grid[i] = -1 end
    for iy = 1, SIDE - 2 do for ix = 1, SIDE - 2 do
        local x, y = ix * step - REACH, iy * step - REACH
        local u, v = (x * c + y * s) / long, (y * c - x * s) * long
        local d2 = u * u + v * v
        if d2 < 2.4 then
            local a, b = x * 2.1 + 16, y * 2.1 + 16
            local rough = noise(a, b) * 0.53 + noise(a * 2.1 + 7, b * 2.1) * 0.28
                + noise(a * 4.3, b * 4.3 + 5) * 0.14 + noise(a * 8.7 + 3, b * 8.7) * 0.05
            local steep = max(0, d2 - 0.8) -- the sea wins well before the grid ends
            grid[iy * SIDE + ix] = 0.62 - d2 * 0.95 - steep * steep * 1.6 + (rough - 0.5) * wild
        end
    end end
    return grid
end

-- Sorts the lines into the coast, at most two islets and at most one lake, and drops the crumbs.
local function pieces(loops)
    local land, water = {}, {}
    for _, loop in ipairs(loops) do
        local area = Contour.area(loop)
        local list = area > 0 and land or water
        list[#list + 1] = { loop = loop, area = math.abs(area) }
    end
    local function larger(a, b) return a.area > b.area end
    table.sort(land, larger); table.sort(water, larger)
    local coast = land[1]
    if not coast then return end
    local kept = { coast = coast.loop, islets = {}, lakes = {}, area = coast.area }
    for i = 2, min(3, #land) do
        if land[i].area > CRUMB * coast.area then
            kept.islets[#kept.islets + 1] = land[i].loop
            kept.area = kept.area + land[i].area
        end
    end
    for _, lake in ipairs(water) do
        if lake.area > CRUMB * coast.area and Contour.inside(coast.loop, lake.loop[1][1], lake.loop[1][2]) then
            kept.lakes[1] = lake.loop
            kept.area = kept.area - lake.area
            break
        end
    end
    return kept
end

local function rescale(shape)
    local by = 1 / sqrt(shape.area)
    local middle = (SIDE - 1) / 2
    local box = { math.huge, math.huge, -math.huge, -math.huge }
    shape.spare = SIDE -- how many steps the land stays away from the edge of the grid
    local function each(loop)
        for _, p in ipairs(loop) do
            shape.spare = min(shape.spare, p[1], p[2], SIDE - 1 - p[1], SIDE - 1 - p[2])
            p[1], p[2] = (p[1] - middle) * by, (p[2] - middle) * by
            box[1], box[2], box[3], box[4] = min(box[1], p[1]), min(box[2], p[2]), max(box[3], p[1]), max(box[4], p[2])
        end
    end
    each(shape.coast)
    for _, l in ipairs(shape.islets) do each(l) end
    for _, l in ipairs(shape.lakes) do each(l) end
    shape.box = box
end

-- The way across: from a landing place on the shore to a point near the far side, bent a little, never through water.
local function find_way(shape, roll)
    local solid = { shape.coast, shape.lakes[1] }
    local FINE = 40
    local x0, y0, x1, y1 = unpack(shape.box)
    local step = max(x1 - x0, y1 - y0) / FINE
    local dry = ffi.new("uint8_t[?]", (FINE + 1) * (FINE + 1))
    local scaled = {}
    for i, loop in ipairs(solid) do
        scaled[i] = {}
        for k, p in ipairs(loop) do scaled[i][k] = { (p[1] - x0) / step, (p[2] - y0) / step } end
    end
    Contour.rows(scaled, 0, FINE, function(y, a, b) for x = max(0, a), min(FINE, b) do dry[y * (FINE + 1) + x] = 1 end end)
    local function on_land(x, y)
        local ix, iy = floor((x - x0) / step + 0.5), floor((y - y0) / step + 0.5)
        return ix >= 0 and iy >= 0 and ix <= FINE and iy <= FINE and dry[iy * (FINE + 1) + ix] == 1
    end
    local function truly_on_land(x, y)
        for i, loop in ipairs(solid) do if Contour.inside(loop, x, y) ~= (i == 1) then return false end end
        return true
    end
    local flip = roll() < 0.5 and 1 or -1
    local bend, phase = 0.05 + roll() * 0.07, roll() * 2 * pi

    local straight = {}
    for iy = 4, FINE - 4, 4 do for ix = 4, FINE - 4, 4 do
        local hx, hy = x0 + ix * step, y0 + iy * step
        if on_land(hx, hy) then
            for turn = 0, 11 do
                local ax, ay = cos(turn * pi / 12) * flip, sin(turn * pi / 12) * flip
                local back, forth = 0, 0
                while on_land(hx - ax * (back + step), hy - ay * (back + step)) do back = back + step end
                while on_land(hx + ax * (forth + step), hy + ay * (forth + step)) do forth = forth + step end
                straight[#straight + 1] = { hx = hx, hy = hy, ax = ax, ay = ay, back = back, forth = forth, order = #straight }
            end
        end
    end end
    table.sort(straight, function(a, b)
        local la, lb = a.back + a.forth, b.back + b.forth
        if math.abs(la - lb) > 1e-9 then return la > lb end
        return a.order < b.order
    end)
    for _, curve in ipairs{ bend, 0 } do
        for k = 1, min(60, #straight) do
            local w = straight[k]
            local function shore(dir, reach) -- the last dry point on the straight line
                local near, far = 0, reach + step
                if truly_on_land(w.hx + w.ax * far * dir, w.hy + w.ay * far * dir) then return end
                for _ = 1, 12 do
                    local mid = (near + far) / 2
                    if truly_on_land(w.hx + w.ax * mid * dir, w.hy + w.ay * mid * dir) then near = mid else far = mid end
                end
                return near
            end
            local back, forth = shore(-1, w.back), shore(1, w.forth)
            if back and forth then
                local from, to = -back, forth - (back + forth) * 0.13
                local function at(t)
                    local d = from + (to - from) * t
                    local off = curve * sin(t * 2.2 * pi + phase) * min(1, 6 * t, 6 * (1 - t))
                    return w.hx + w.ax * d - w.ay * off, w.hy + w.ay * d + w.ax * off
                end
                local good = to - from >= SHORTEST_WAY
                for i = 1, 60 do -- with a little land on both sides
                    if not good then break end
                    local x, y = at(i / 60)
                    local beside = min(0.03, i * 0.002)
                    good = truly_on_land(x, y) and truly_on_land(x - w.ay * beside, y + w.ax * beside)
                        and truly_on_land(x + w.ay * beside, y - w.ax * beside)
                end
                if good then
                    shape.at, shape.heading = at, { w.ax, w.ay }
                    -- How far along the way a point lies: 0 at the landing place, 1 at the end.
                    function shape.along(x, y) return ((x - w.hx) * w.ax + (y - w.hy) * w.ay - from) / (to - from) end
                    return true
                end
            end
        end
    end
end

local known = {} -- islands already found, by book

function Isle.of(title, author)
    author = author or ""
    local name = title .. "|" .. author
    if known[name] then return known[name] end
    local roll = Dice.new(Dice.hash(name))
    local shape
    repeat -- now and then the terrain gives a shape that no map can use: then the same dice try again
        shape = pieces(Contour.loops(terrain(roll), SIDE, SIDE))
        if shape then rescale(shape) end
        local box = shape and shape.box
    until box and box[3] - box[1] < WIDEST and box[4] - box[2] < TALLEST and find_way(shape, roll)
    shape.land = Dice.hash(author ~= "" and author or title) % Isle.LANDSCAPES
    shape.seed = Dice.hash(name)
    known[name] = shape
    return shape
end

-- A short name for the exact island: its coast, the way across and its kind of land.
function Isle.mark(shape)
    local text = { shape.land }
    local function add(x, y) text[#text + 1] = ("%.2f %.2f"):format(x, y) end
    for _, p in ipairs(shape.coast) do add(p[1], p[2]) end
    for k = 0, 10 do add(shape.at(k / 10)) end
    return bit.tohex(Dice.hash(table.concat(text, " ")))
end

return Isle
