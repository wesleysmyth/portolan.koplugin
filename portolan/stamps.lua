-- The symbols of the map. Each one is drawn by hand at x, y (its foot) with a size, a pen width u and its own dice.
local floor, max, min, sin, cos, pi = math.floor, math.max, math.min, math.sin, math.cos, math.pi

local Stamps = {}

-- Turns pairs of numbers, in units of the symbol, into a shape on the paper.
local function shape(x, y, size, ...)
    local flat, points = { ... }, {}
    for i = 1, #flat, 2 do points[#points + 1] = { x + flat[i] * size, y + flat[i + 1] * size } end
    return points
end

-- A limb: a body along a line, wide at the start and narrow at the end.
local function limb(ink, line, from, to, pen)
    local one, other = {}, {}
    for i, p in ipairs(line) do
        local a, b = line[max(1, i - 1)], line[min(#line, i + 1)]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local d = math.sqrt(dx * dx + dy * dy)
        local half = (from + (to - from) * (i - 1) / (#line - 1)) / 2
        one[i] = { p[1] - dy / d * half, p[2] + dx / d * half }
        other[i] = { p[1] + dy / d * half, p[2] - dx / d * half }
    end
    local body = {}
    for i = 1, #one do body[i] = one[i] end
    for i = #other, 1, -1 do body[#body + 1] = other[i] end
    ink:fill(body, 255)
    ink:path(one, pen); ink:path(other, pen)
    ink:line(one[#one][1], one[#one][2], other[#other][1], other[#other][2], pen)
end

local function waves(ink, x, y, wide, u)
    local n = max(2, floor(wide / (9 * u)))
    local step = wide * 2 / n
    for k = 0, n - 1 do
        local a = x - wide + k * step
        ink:path({ { a, y }, { a + step * 0.28, y - 2.2 * u }, { a + step * 0.56, y } }, 0.9 * u, 40)
    end
end

function Stamps.peak(ink, x, y, size, u, roll)
    local h, wl, wr = size * (0.95 + roll() * 0.35), size * (0.55 + roll() * 0.2), size * (0.6 + roll() * 0.25)
    local px = x + (roll() - 0.5) * size * 0.2
    local left, right = { { x - wl, y } }, { { px, y - h } }
    for k = 1, 3 do
        left[k + 1] = { x - wl + (px - x + wl) * k / 4 + (roll() - 0.5) * size * 0.09, y - h * k / 4 }
        right[k + 1] = { px + (x + wr - px) * k / 4 + (roll() - 0.5) * size * 0.09, y - h * (1 - k / 4) }
    end
    left[5], right[5] = { px, y - h }, { x + wr, y }
    local body = {}
    for _, p in ipairs(left) do body[#body + 1] = p end
    for _, p in ipairs(right) do body[#body + 1] = p end
    ink:fill(body, 255)
    ink:path(left, 1.1 * u); ink:path(right, 1.7 * u)
    for k = 1, 6 do -- hatching on the side away from the light
        local t = k / 7
        local sx, sy, l = px + (x + wr - px) * t * 0.96, y - h * (1 - t), size * (0.14 + 0.18 * t)
        ink:line(sx, sy, sx - l * 0.55, sy + l, 0.8 * u, 30)
    end
end

function Stamps.hill(ink, x, y, size, u, roll)
    local arc, tall = {}, 0.40 + roll() * 0.12
    for k = 0, 10 do
        local a = pi * k / 10
        arc[k + 1] = { x - cos(a) * size * 0.62, y - sin(a) * size * tall }
    end
    ink:fill(arc, 255); ink:path(arc, 1.2 * u)
    for k = 1, 3 do
        local a = pi * (0.62 + k * 0.09)
        local sx, sy = x - cos(a) * size * 0.56, y - sin(a) * size * tall * 0.92
        ink:line(sx, sy, sx - size * 0.05, sy + size * 0.16, 0.8 * u, 40)
    end
end

function Stamps.pine(ink, x, y, size, u, roll)
    local s = size * (0.75 + roll() * 0.25)
    ink:line(x, y - s * 0.2, x, y, 1.1 * u)
    for k = 0, 1 do
        local foot, half = y - s * (0.16 + k * 0.32), s * (0.27 - k * 0.07)
        ink:outline({ { x - half, foot }, { x, foot - s * 0.5 }, { x + half, foot } }, 0.9 * u)
        ink:line(x + half * 0.25, foot - s * 0.28, x + half * 0.55, foot - s * 0.04, 0.9 * u, 30)
    end
end

function Stamps.tree(ink, x, y, size, u, roll)
    local r = size * (0.24 + roll() * 0.06)
    ink:line(x, y - r * 0.9, x, y, 1.2 * u)
    ink:disc(x, y - r * 1.7, r + 0.5 * u, 0); ink:disc(x, y - r * 1.7, r - 0.55 * u, 255)
    ink:line(x + r * 0.35, y - r * 2.2, x + r * 0.5, y - r * 1.4, 0.9 * u, 30)
    ink:line(x + r * 0.05, y - r * 1.8, x + r * 0.15, y - r * 1.2, 0.8 * u, 60)
end

function Stamps.palm(ink, x, y, size, u, roll)
    local lean, s = (roll() - 0.5) * 0.5, size * (0.8 + roll() * 0.2)
    local tx, ty = x + lean * s, y - s * 0.8
    ink:path({ { x, y }, { x + lean * s * 0.3, y - s * 0.4 }, { tx, ty } }, 1.3 * u)
    for k = -2, 2 do
        local out = k * 0.24 + (k == 0 and 0.06 or 0)
        ink:path({ { tx, ty }, { tx + out * s * 0.8, ty - s * (0.2 - math.abs(k) * 0.035) }, { tx + out * s * 1.35, ty + s * (math.abs(k) * 0.09 - 0.1) } }, 1.0 * u)
    end
    ink:line(x - s * 0.18, y, x + s * 0.18, y, 0.9 * u, 40)
end

function Stamps.dune(ink, x, y, size, u, roll)
    local arc, tall = {}, size * (0.18 + roll() * 0.08)
    for k = 0, 10 do arc[k + 1] = { x + (k / 5 - 1) * size * 0.6, y - sin(pi * (k / 10) ^ 1.4) * tall } end
    ink:path(arc, 1.0 * u)
    for k = 1, 4 do ink:disc(x + size * (0.02 + k * 0.11), y - tall * (0.62 - k * 0.12), 0.35 * u, 60) end
end

function Stamps.tuft(ink, x, y, size, u, roll)
    local s = size * (0.34 + roll() * 0.1)
    for k = -2, 2 do ink:line(x + k * s * 0.16, y, x + k * s * 0.42, y - s * (1 - math.abs(k) * 0.2), 0.9 * u, 20) end
    ink:line(x - s * 0.9, y, x + s * 0.9, y, 0.8 * u, 60)
end

function Stamps.house(ink, x, y, size, u, roll)
    local s = size * 0.46
    if roll() < 0.22 then -- a church among the houses
        ink:outline(shape(x, y, s, -0.8, 0, -0.8, -1.3, -0.45, -2.3, -0.1, -1.3, -0.1, 0), 0.9 * u)
    end
    ink:outline(shape(x, y, s, -0.1, 0, -0.1, -0.7, 1, -0.7, 1, 0), 0.9 * u)
    ink:outline(shape(x, y, s, -0.25, -0.68, 0.15, -1.25, 0.85, -1.25, 1.15, -0.68), 0.9 * u, 120)
end

-- Two kinds of symbol for each landscape: one for the high ground, one for the rest.
Stamps.landscapes = {
    [0] = { "peak", "pine" }, { "hill", "tree" }, { "peak", "tuft" }, { "dune", "palm" }, { "hill", "pine" }, { "house", "tree" }, { "peak", "hill" },
}

Stamps.TALL = 1.45 -- a tent, in halves of its width
Stamps.WEEK = 90   -- the body of a large tent. A small one is white: on paper this small, nobody tells them apart by their size

function Stamps.tent(ink, x, y, size, u, body)
    ink:outline({ { x - size, y }, { x, y - size * Stamps.TALL }, { x + size, y } }, 1.0 * u, body)
    ink:line(x, y - size * Stamps.TALL, x + size * 0.12, y, 0.9 * u)
end

function Stamps.cross(ink, x, y, size, u)
    for _, pen in ipairs{ { 4.4 * u, 255 }, { 2.3 * u, 0 } } do
        ink:line(x - size, y - size, x + size, y + size, pen[1], pen[2])
        ink:line(x - size, y + size, x + size, y - size, pen[1], pen[2])
    end
end

function Stamps.flag(ink, x, y, size, u)
    ink:line(x, y, x, y - size * 1.5, 3.6 * u, 255)
    ink:line(x, y, x, y - size * 1.5, 1.4 * u)
    ink:fill({ { x, y - size * 1.5 }, { x + size, y - size * 1.15 }, { x, y - size * 0.8 } }, 0)
end

function Stamps.wreck(ink, x, y, size, u)
    local function tilt(...)
        local points = shape(0, 0, size, ...)
        for _, p in ipairs(points) do p[1], p[2] = x + p[1] * 0.94 - p[2] * 0.34, y + p[1] * 0.34 + p[2] * 0.94 end
        return points
    end
    ink:path(tilt(-0.2, -0.2, -0.25, -1.45), 1.4 * u); ink:path(tilt(-0.7, -1.0, 0.25, -1.08), 1.2 * u)
    ink:path(tilt(-0.68, -1.0, -0.55, -0.55, -0.3, -0.7, -0.24, -0.62), 0.9 * u) -- a torn sail
    ink:path(tilt(0.45, -0.2, 0.47, -0.75, 0.7, -0.95), 1.3 * u)
    ink:outline(tilt(-1.15, -0.3, -0.7, 0.35, 0.75, 0.35, 1.15, -0.32, 0.75, -0.16, -0.7, -0.16), 1.3 * u)
    ink:path(tilt(-0.9, 0.02, 0.95, 0.02), 0.8 * u, 60)
    ink:fill(tilt(0.1, 0.05, 0.35, 0, 0.42, 0.24, 0.18, 0.28), 0) -- the leak
    ink:outline(shape(x, y, size, 0.75, 0.72, 0.95, 0.2, 1.2, 0.05, 1.4, 0.35, 1.55, 0.72), 1.1 * u)
    waves(ink, x, y + size * 0.78, size * 1.5, u)
end

function Stamps.ship(ink, x, y, size, u, bow)
    local function at(...)
        local points = shape(0, 0, size, ...)
        for _, p in ipairs(points) do p[1], p[2] = x + p[1] * bow, y + p[2] end
        return points
    end
    ink:fill(at(-1.0, -0.12, -0.72, 0.42, 0.62, 0.42, 1.05, -0.2, 0.7, 0, -0.62, 0, -0.68, -0.12), 0)
    ink:path(at(0.9, -0.12, 1.4, -0.42), 1.1 * u)
    for _, mast in ipairs{ { -0.42, 0.4 }, { 0.24, 0.5 } } do
        local m, wide = mast[1], mast[2]
        ink:path(at(m, 0, m, -1.62), 1.1 * u)
        ink:fill(at(m, -1.62, m - 0.34, -1.52, m, -1.42), 0)
        for k = 0, 1 do
            local top, half = -1.38 + k * 0.62, wide * (0.72 + k * 0.28)
            ink:outline(at(m - half * 0.85, top, m + half * 0.85, top, m + half * 1.1, top + 0.3, m + half, top + 0.54, m, top + 0.45, m - half, top + 0.54, m - half * 0.8, top + 0.3), 1.0 * u)
        end
    end
    waves(ink, x, y + size * 0.62, size * 1.35, u)
end

function Stamps.serpent(ink, x, y, size, u)
    local function hump(at, r, thick)
        local arc = {}
        for k = 0, 14 do local a = pi * k / 14; arc[k + 1] = { x + size * (at - cos(a) * r), y - size * sin(a) * r * 1.15 } end
        limb(ink, arc, thick * size, thick * size, 1.1 * u)
        for k = 3, 11, 2 do -- scales
            local a = pi * k / 14
            local cx, cy = x + size * (at - cos(a) * (r + thick * 0.2)), y - size * sin(a) * (r + thick * 0.2) * 1.15
            ink:line(cx, cy, cx + size * 0.05, cy + size * 0.07, 0.8 * u, 50)
        end
    end
    limb(ink, shape(x, y, size, 1.28, 0.02, 1.34, -0.3, 1.5, -0.5, 1.72, -0.52), 0.15 * size, 0.03 * size, 1.1 * u)
    ink:outline(shape(x, y, size, 1.66, -0.5, 1.74, -0.78, 1.86, -0.55, 2.02, -0.42, 1.76, -0.42), 1.0 * u)
    hump(0.92, 0.26, 0.17); hump(0.16, 0.34, 0.21)
    local neck = {}
    for k = 0, 12 do local t = k / 12; neck[k + 1] = { x + size * (-0.62 - 0.2 * sin(t * pi * 1.15) - 0.1 * t), y - size * 1.12 * t } end
    limb(ink, neck, 0.26 * size, 0.16 * size, 1.1 * u)
    for k = 2, 10, 2 do ink:line(neck[k][1] + size * 0.1, neck[k][2] - size * 0.02, neck[k][1] + size * 0.17, neck[k][2] - size * 0.08, 0.9 * u) end
    ink:outline(shape(x, y, size, -0.52, -1.05, -0.5, -1.26, -0.66, -1.36, -0.86, -1.32, -1.16, -1.16, -1.14, -1.08, -0.92, -1.08, -1.1, -0.98, -1.04, -0.92, -0.74, -0.94), 1.1 * u)
    ink:disc(x - size * 0.76, y - size * 1.2, 0.9 * u, 0)
    waves(ink, x + size * 0.3, y + size * 0.1, size * 1.5, u)
end

function Stamps.whale(ink, x, y, size, u)
    ink:outline(shape(x, y, size, -1.12, 0.02, -1.18, -0.3, -1.02, -0.58, -0.66, -0.76, -0.2, -0.76, 0.28, -0.56, 0.72, -0.26, 0.98, -0.3, 1.1, -0.62,
        0.82, -0.94, 1.02, -0.92, 1.18, -0.8, 1.36, -0.98, 1.56, -1.0, 1.32, -0.62, 1.28, -0.26, 1.06, 0.02), 1.3 * u)
    ink:path(shape(x, y, size, -1.17, -0.2, -0.9, -0.12, -0.66, -0.2), 1.0 * u)
    ink:disc(x - size * 0.6, y - size * 0.36, 1.1 * u, 0)
    for k = 0, 3 do ink:path(shape(x, y, size, -0.9 + k * 0.17, -0.06, -0.85 + k * 0.17, 0.01), 0.8 * u, 50) end
    for side = -1, 1, 2 do
        ink:path(shape(x, y, size, -0.46, -0.8, -0.46 + side * 0.06, -1.12, -0.46 + side * 0.2, -1.26, -0.46 + side * 0.34, -1.2, -0.46 + side * 0.38, -1.06), 1.0 * u)
    end
    waves(ink, x, y + size * 0.1, size * 1.5, u)
end

function Stamps.kraken(ink, x, y, size, u)
    local arms = { { -0.95, 1.0, -1 }, { -0.35, 1.5, -1 }, { 0.3, 1.35, 1 }, { 0.95, 0.85, 1 } }
    for _, arm in ipairs(arms) do
        local line, px, py, heading = {}, x + arm[1] * size, y + size * 0.04, -pi / 2
        for k = 0, 22 do
            line[k + 1] = { px, py }
            local t = k / 22
            heading = -pi / 2 - arm[3] * 0.35 * sin(t * pi) + arm[3] * 4.4 * max(0, t - 0.35) ^ 1.6
            px, py = px + cos(heading) * size * arm[2] / 17, py + sin(heading) * size * arm[2] / 17
        end
        limb(ink, line, 0.26 * size, 0.03 * size, 1.1 * u)
        for k = 2, 11, 2 do ink:disc(line[k][1] - arm[3] * size * 0.04, line[k][2], 0.55 * u, 30) end
    end
    waves(ink, x, y + size * 0.1, size * 1.4, u)
end

Stamps.creatures = { "serpent", "whale", "kraken" }

function Stamps.compass(ink, x, y, r, u)
    for k = 0, 71 do ink:disc(x + sin(k * pi / 36) * r * 0.78, y - cos(k * pi / 36) * r * 0.78, 0.45 * u, 0) end
    -- Eight small points, four middling ones, and the four large ones on top: how many, where they start, how long.
    for _, star in ipairs{ { 8, 1 / 16, 0.46 }, { 4, 1 / 8, 0.68 }, { 4, 0, 1 } } do
        for k = 0, star[1] - 1 do
            local a = (star[2] + k / star[1]) * 2 * pi
            local tip = r * star[3]
            local waist = r * 0.17 * (0.5 + star[3] * 0.5)
            local tx, ty = x + sin(a) * tip, y - cos(a) * tip
            local lx, ly = x + sin(a - pi / 4) * waist, y - cos(a - pi / 4) * waist
            local rx, ry = x + sin(a + pi / 4) * waist, y - cos(a + pi / 4) * waist
            ink:outline({ { x, y }, { lx, ly }, { tx, ty } }, 0.9 * u)
            ink:outline({ { x, y }, { tx, ty }, { rx, ry } }, 0.9 * u, 0)
        end
    end
    ink:disc(x, y, r * 0.07, 0); ink:disc(x, y, r * 0.07 - 1.1 * u, 255)
    ink:outline(shape(x, y - r * 1.02, r * 0.11, 0, 0, -0.7, -0.75, 0, -1.9, 0.7, -0.75), 0.9 * u) -- north
end

-- The plate behind the title: corners cut round, a thin line inside a thick one.
function Stamps.plate(ink, x1, y1, x2, y2, u)
    for _, line in ipairs{ { 0, 1.7 * u }, { 3.6 * u, 0.8 * u } } do
        local d, r, outline = line[1], 8 * u, {}
        for corner = 0, 3 do
            local right, low = corner == 1 or corner == 2, corner >= 2
            local cx, cy = right and x2 - d or x1 + d, low and y2 - d or y1 + d
            for k = 0, 6 do
                local a = pi / 2 * (corner + 1) - pi / 2 * k / 6
                outline[#outline + 1] = { cx + cos(a) * r, cy + sin(a) * r }
            end
        end
        ink:outline(outline, line[2])
    end
end

return Stamps
