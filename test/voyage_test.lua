local T = ...
local ffi = require("ffi")
local Voyage = require("portolan/voyage")

local STEP = 4

-- A small sea of 400 x 300 points as the chart surveys it: islands and names are boxes { x1, y1, x2, y2 }.
local function sea(islands, names)
    local gw, gh = 101, 76
    local map = { step = STEP, gw = gw, gh = gh, owner = ffi.new("int16_t[?]", gw * gh), quiet = ffi.new("uint8_t[?]", gw * gh), far = ffi.new("double[?]", gw * gh) }
    for i = 0, gw * gh - 1 do
        local x, y = i % gw * STEP, math.floor(i / gw) * STEP
        map.far[i] = 1e9
        for n, b in ipairs(islands) do
            local dx, dy = math.max(b[1] - x, x - b[3]), math.max(b[2] - y, y - b[4])
            local inside = dx <= 0 and dy <= 0
            if inside then map.owner[i] = n end
            map.far[i] = math.min(map.far[i], inside and -math.max(dx, dy) or math.sqrt(math.max(0, dx) ^ 2 + math.max(0, dy) ^ 2))
        end
        for _, b in ipairs(names or {}) do if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then map.quiet[i] = 1 end end
    end
    function map.at(p) return math.floor(p[2] / STEP + 0.5) * gw + math.floor(p[1] / STEP + 0.5) end
    return map
end

local function sail(map, from, to, home) return Voyage.pilot(map, 1, function() end)(from, to, home or 0) end

local function far(p, q) return math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2) end
local function length(way) local n = 0; for i = 2, #way do n = n + far(way[i - 1], way[i]) end return n end

T.test("over the open sea the way is nearly straight, from the one place to the other", function()
    for _, goal in ipairs{ { 360, 40 }, { 360, 150 }, { 200, 280 }, { 30, 20 }, { 330, 235 } } do
        local from, way = { 40, 150 }, sail(sea{}, { 40, 150 }, goal)
        T.ok(far(way[1], from) <= STEP and far(way[#way], goal) <= STEP, "it doesn't join the two places")
        T.ok(length(way) < 1.09 * far(from, goal) + 2 * STEP, ("a detour to %d, %d: %d instead of %d"):format(goal[1], goal[2], length(way), far(from, goal)))
    end
end)

T.test("it sails around land, and keeps away from the shore where there is room", function()
    local map = sea{ { 160, 60, 240, 200 } }
    for _, goal in ipairs{ { 360, 150 }, { 360, 100 } } do
        local nearest = 1e9
        for _, p in ipairs(sail(map, { 40, 150 }, goal)) do
            T.equal(map.owner[map.at(p)], 0, "on land")
            nearest = math.min(nearest, map.far[map.at(p)])
        end
        T.ok(nearest >= 6, "it scrapes along the coast: " .. nearest)
    end
end)

T.test("it leaves its own island towards the next one, whichever side that is", function()
    local map = sea{ { 120, 90, 280, 210 } }
    for name, goal in pairs{ right = { 380, 150 }, left = { 20, 150 }, below = { 200, 290 } } do
        local out
        for _, p in ipairs(sail(map, { 200, 150 }, goal, 1)) do if not out and map.owner[map.at(p)] == 0 then out = p end end
        T.ok(name == "right" and out[1] > 276 or name == "left" and out[1] < 124 or name == "below" and out[2] > 206, ("%s: into the sea at %d, %d"):format(name, out[1], out[2]))
    end
end)

T.test("it goes around a name, and under one only if there is no other way", function()
    local map = sea({}, { { 180, 110, 220, 190 } })
    for _, p in ipairs(sail(map, { 40, 150 }, { 360, 150 })) do T.equal(map.quiet[map.at(p)], 0, "under a name that it could have passed") end
    map = sea({}, { { 180, 0, 220, 300 } })
    local way = sail(map, { 40, 150 }, { 360, 150 })
    T.ok(far(way[#way], { 360, 150 }) <= STEP, "it never arrived")
end)

T.test("a landing place that is shut in by land is still reached", function()
    local map = sea{ { 300, 90, 390, 110 }, { 300, 190, 390, 210 }, { 300, 90, 320, 210 }, { 370, 90, 390, 210 } }
    local way = sail(map, { 40, 150 }, { 345, 150 })
    T.ok(far(way[#way], { 345, 150 }) <= STEP, "it never arrived")
end)

T.test("two ways of the same length are not told apart by the last digit of a distance, because that is another one on every machine", function()
    local function course(noise) -- in a channel with two lanes, as good as each other: where to change over?
        local map, text = sea{ { 0, 0, 400, 138 }, { 0, 162, 400, 300 } }, {}
        for i = 0, map.gw * map.gh - 1 do map.far[i] = map.far[i] * (1 + 1e-14 * ((i + 1) * noise % 13 - 6)) end
        for i, p in ipairs(sail(map, { 40, 146 }, { 360, 154 })) do text[i] = ("%.6f %.6f"):format(p[1], p[2]) end
        return table.concat(text, ", ")
    end
    local here = course(0)
    for _, noise in ipairs{ 7919, 104729, 1299709 } do T.equal(course(noise) == here, true, "another machine draws another route") end
end)
