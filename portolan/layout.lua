-- Finds places on the paper: every box as large as possible, none touching another.
local ffi = require("ffi")
local floor, max, min, sqrt, abs = math.floor, math.max, math.min, math.sqrt, math.abs

local Layout = {}

-- The voyage winds down the page: one row to the right, the next to the left, so neighbours in time are neighbours at sea.
local function set_out(n, w, area, fixed, rows)
    local wide, tall = area[3] - area[1], area[4] - area[2]
    local taken, sum = 0, 0
    for _, f in ipairs(fixed) do taken = taken + f[3] - f[1] end
    for i = 1, n do sum = sum + w[i] end
    local share = (taken + sum) / rows
    local x, y, i, gone = ffi.new("double[?]", n + 1), ffi.new("double[?]", n + 1), 1, 0
    for row = 1, rows do
        local first, width = i, row == 1 and taken or 0
        while i <= n and n - i >= rows - row and (row == rows or i == first or gone + width + w[i] / 2 <= share * row) do
            width = width + w[i]; i = i + 1
        end
        gone = gone + width
        local at = row == 1 and taken or 0
        for k = first, i - 1 do
            local along = (at + w[k] / 2) / width
            if row % 2 == 0 then along = 1 - along end
            x[k], y[k] = area[1] + along * wide, area[2] + (row - 0.5) / rows * tall
            at = at + w[k]
        end
    end
    return x, y
end

-- Pushes overlapping boxes apart until none is left. Gives up when that gets nowhere.
local function settle(n, w, h, area, fixed, rows)
    local left, top, right, bottom = area[1], area[2], area[3], area[4]
    local x, y = set_out(n, w, area, fixed, rows)
    local function hold(i)
        x[i] = max(left + w[i] / 2, min(right - w[i] / 2, x[i]))
        y[i] = max(top + h[i] / 2, min(bottom - h[i] / 2, y[i]))
    end
    for i = 1, n do
        if w[i] > right - left or h[i] > bottom - top then return end
        hold(i)
    end
    local before = math.huge
    for round = 1, 400 do
        local overlap = 0
        for i = 1, n do
            for k = 1, #fixed do
                local f = fixed[k]
                local dx, dy = x[i] - (f[1] + f[3]) / 2, y[i] - (f[2] + f[4]) / 2
                local over_x, over_y = (w[i] + f[3] - f[1]) / 2 - abs(dx), (h[i] + f[4] - f[2]) / 2 - abs(dy)
                if over_x > 0 and over_y > 0 then
                    overlap = overlap + min(over_x, over_y)
                    if over_x < over_y then x[i] = x[i] + (dx < 0 and -over_x or over_x)
                    else y[i] = y[i] + (dy < 0 and -over_y or over_y) end
                    hold(i)
                end
            end
            for j = i + 1, n do
                local dx, dy = x[j] - x[i], y[j] - y[i]
                local over_x, over_y = (w[i] + w[j]) / 2 - abs(dx), (h[i] + h[j]) / 2 - abs(dy)
                if over_x > 0 and over_y > 0 then
                    overlap = overlap + min(over_x, over_y)
                    if over_x < over_y then
                        local by = (dx < 0 and -over_x or over_x) * 0.51
                        x[i], x[j] = x[i] - by, x[j] + by
                    else
                        local by = (dy < 0 and -over_y or over_y) * 0.51
                        y[i], y[j] = y[i] - by, y[j] + by
                    end
                    hold(i); hold(j)
                end
            end
        end
        if overlap < 0.005 then return x, y end
        if round % 40 == 0 then
            if overlap > before * 0.6 then return end
            before = overlap
        end
    end
end

-- items: in reading order, each with box(scale) giving the width and height it needs at that scale.
-- area: { left, top, right, bottom }. fixed: boxes of the same kind that must stay free.
-- Returns the scale and the top left corner of each item, or nothing if there is no room even at the smallest scale.
function Layout.pack(items, area, fixed, pause)
    local n, wide, tall = #items, area[3] - area[1], area[4] - area[2]
    local w, h = ffi.new("double[?]", n + 1), ffi.new("double[?]", n + 1)
    local room = wide * tall
    for _, f in ipairs(fixed) do room = room - (f[3] - f[1]) * (f[4] - f[2]) end
    local fill = 0.82 - 0.36 / sqrt(n) -- few books leave open sea around them
    local scale = sqrt(room)
    while scale > 4 do
        local used, sum_w, sum_h = 0, 0, 0
        for i = 1, n do
            w[i], h[i] = items[i].box(scale)
            used, sum_w, sum_h = used + w[i] * h[i], sum_w + w[i], sum_h + h[i]
        end
        if used < room * fill then
            local ideal = sqrt(n * tall / wide * sum_w / sum_h) -- this many rows fill the paper evenly
            for _, off in ipairs{ 0.5, 0, 1 } do
                local x, y = settle(n, w, h, area, fixed, max(1, min(n, floor(ideal + off))))
                if x then
                    local places = {}
                    for i = 1, n do places[i] = { x[i] - w[i] / 2, y[i] - h[i] / 2 } end
                    return scale, places
                end
                if pause then pause() end
            end
        end
        scale = scale * 0.96
    end
end

return Layout
