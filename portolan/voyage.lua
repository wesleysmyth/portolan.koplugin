-- Finds the way over the sea from one book to the next, on the map that the chart has made of it.
local ffi = require("ffi")
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

local Voyage = {}

local LAND, WRITTEN = 400, 45     -- what a step costs that should not be taken, where one over the open sea costs 1
local OFFING, SHY = 13, 0.22      -- closer to the shore than this, each point of nearness adds so much
local UNKNOWN = 1e18

-- Gives back first whatever was put in with the smallest number.
local function new_queue()
    local things, numbers, n = {}, {}, 0
    local queue = {}
    function queue.put(thing, number)
        n = n + 1
        local at = n
        while at > 1 do
            local up = floor(at / 2)
            if numbers[up] <= number then break end
            things[at], numbers[at] = things[up], numbers[up]
            at = up
        end
        things[at], numbers[at] = thing, number
    end
    function queue.take()
        if n == 0 then return end
        local first, thing, number, at = things[1], things[n], numbers[n], 1
        n = n - 1
        while 2 * at <= n do
            local down = 2 * at
            if down < n and numbers[down + 1] < numbers[down] then down = down + 1 end
            if numbers[down] >= number then break end
            things[at], numbers[at] = things[down], numbers[down]
            at = down
        end
        things[at], numbers[at] = thing, number
        return first
    end
    return queue
end

-- Turns the corners of the grid into bends. A point stays where it is if the bend would leave the open water.
local function soften(way, open)
    for _ = 1, 3 do
        local softer = {}
        for i, p in ipairs(way) do
            local reach, x, y = min(2, i - 1, #way - i), 0, 0
            for k = i - reach, i + reach do x, y = x + way[k][1], y + way[k][2] end
            local q = { x / (2 * reach + 1), y / (2 * reach + 1) }
            softer[i] = open(q) and q or p
        end
        way = softer
    end
    return way
end

-- What a step to each place costs. Four cells of the map are one place here: the dots of a route lie further apart than that, and the search is done in a third of the time.
local function prices(map, u, pause)
    local wide, high = floor(map.gw / 2), floor(map.gh / 2)
    local price, land = ffi.new("double[?]", wide * high), ffi.new("int16_t[?]", wide * high)
    for y = 0, high - 1 do
        for x = 0, wide - 1 do
            local at, most = y * wide + x, 1
            for cy = 2 * y, 2 * y + 1 do
                for cx = 2 * x, 2 * x + 1 do
                    local i = cy * map.gw + cx
                    if map.owner[i] ~= 0 then land[at], most = map.owner[i], LAND end
                    most = max(most, map.quiet[i] == 1 and WRITTEN or 1 + (OFFING - map.far[i] / u) * SHY)
                end
            end
            price[at] = floor(most * 64 + 0.5) / 64 -- or, between two ways of the same length, the last digit of a sine would decide, and that is another one on every machine
        end
        if y % 32 == 0 then pause() end
    end
    return price, land, wide, high
end

-- Returns a function that finds the way from one point to another. The land number "home" is walked across like open sea, all other land is sailed around.
function Voyage.pilot(map, u, pause)
    local price, land, wide, high = prices(map, u, pause)
    local spent, before, done = ffi.new("double[?]", wide * high), ffi.new("int32_t[?]", wide * high), ffi.new("uint8_t[?]", wide * high)
    local function cell(v) return floor(v / map.step + 0.5) end
    local function place(p) return max(1, min(high - 2, floor(cell(p[2]) / 2))) * wide + max(1, min(wide - 2, floor(cell(p[1]) / 2))) end
    local function open(p) local i = cell(p[2]) * map.gw + cell(p[1]); return map.owner[i] == 0 and map.quiet[i] == 0 end
    return function(from, to, home)
        local start, goal, queue = place(from), place(to), new_queue()
        local goal_x, goal_y = goal % wide, floor(goal / wide)
        for i = 0, wide * high - 1 do spent[i], done[i] = UNKNOWN, 0 end
        spent[start], before[start] = 0, -1
        queue.put(start, 0)
        local seen = 0
        for here in queue.take do
            if here == goal then break end
            if done[here] == 0 then -- a place found again on a better way is in the queue twice
                done[here], seen = 1, seen + 1
                local x, y = here % wide, floor(here / wide)
                for ny = max(1, y - 1), min(high - 2, y + 1) do
                    for nx = max(1, x - 1), min(wide - 2, x + 1) do
                        local there = ny * wide + nx
                        local total = spent[here] + (home ~= 0 and land[there] == home and 1 or price[there]) * (nx ~= x and ny ~= y and 1.4142 or 1)
                        if total < spent[there] then
                            spent[there], before[there] = total, here
                            queue.put(there, total + sqrt((nx - goal_x) ^ 2 + (ny - goal_y) ^ 2))
                        end
                    end
                end
                if seen % 512 == 0 then pause() end
            end
        end
        local back, way, at = {}, { from }, before[goal]
        while at > -1 and before[at] > -1 do back[#back + 1] = at; at = before[at] end
        for k = #back, 1, -1 do way[#way + 1] = { (back[k] % wide * 2 + 0.5) * map.step, (floor(back[k] / wide) * 2 + 0.5) * map.step } end
        way[#way + 1] = to
        return soften(way, open)
    end
end

return Voyage
