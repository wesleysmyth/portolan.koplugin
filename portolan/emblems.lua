-- Twenty small emblems, one for each kind of book. They are drawn with the pen of the coast: it presses harder on the side away from the light.
-- Emblems.love(ink, x, y, size) draws a heart around x, y, about as large as the size, and returns the box that it fills. Without ink it only returns the box.
-- The points of the drawings are parts of the size, and y grows downwards.
local sin, cos, pi, sqrt, max, min = math.sin, math.cos, math.pi, math.sqrt, math.max, math.min

local Emblems = {}

-- Passes everything on to the ink, if there is any, and keeps the box that it fills.
local Tracer = {}
Tracer.__index = Tracer

function Tracer:reach(x, y, r)
    local b = self.box
    b[1], b[2], b[3], b[4] = min(b[1], x - r), min(b[2], y - r), max(b[3], x + r), max(b[4], y + r)
end

function Tracer:fill(shape, tone)
    for _, p in ipairs(shape) do self:reach(p[1], p[2], 0.5) end
    if self.ink then self.ink:fill(shape, tone) end
end

function Tracer:line(x1, y1, x2, y2, thick, tone)
    local r = max(1, thick) / 2 + 0.5
    self:reach(x1, y1, r); self:reach(x2, y2, r)
    if self.ink then self.ink:line(x1, y1, x2, y2, thick, tone) end
end

function Tracer:disc(x, y, r, tone)
    self:reach(x, y, r + 0.5)
    if self.ink then self.ink:disc(x, y, r, tone) end
end

local Pen = {}
Pen.__index = Pen

-- { x1, y1, x2, y2, ... } as a shape
local function points(flat)
    local shape = {}
    for i = 1, #flat, 2 do shape[#shape + 1] = { flat[i], flat[i + 1] } end
    return shape
end

-- A soft line through all the points, or around them if it is closed.
local function curve(flat, closed)
    local p, line = points(flat), {}
    local n = #p
    local function get(i) return closed and p[(i - 1) % n + 1] or p[max(1, min(n, i))] end
    for i = 1, closed and n or n - 1 do
        local a, b, c, d = get(i - 1), get(i), get(i + 1), get(i + 2)
        for k = 0, 7 do
            local t, q = k / 8, {}
            for j = 1, 2 do
                q[j] = 0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t ^ 2 + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ^ 3)
            end
            line[#line + 1] = q
        end
    end
    if not closed then line[#line + 1] = p[n] end
    return line
end

-- A part of an ellipse, which may be turned.
local function arc(x, y, rx, ry, from, to, turn)
    local line, c, s = {}, cos(turn or 0), sin(turn or 0)
    for k = 0, 36 do
        local a = from + (to - from) * k / 36
        local ex, ey = cos(a) * rx, sin(a) * ry
        line[k + 1] = { x + ex * c - ey * s, y + ex * s + ey * c }
    end
    return line
end

local function circle(x, y, r)
    local shape = arc(x, y, r, r, 0, 2 * pi)
    shape[#shape] = nil -- the same point as the first
    return shape
end

function Pen:at(p) return { self.x + (p[1] * self.cos - p[2] * self.sin) * self.size, self.y + (p[1] * self.sin + p[2] * self.cos) * self.size } end

function Pen:solid(shape, tone)
    local on_paper = {}
    for i, p in ipairs(shape) do on_paper[i] = self:at(p) end
    self.ink:fill(on_paper, tone or 0)
end

function Pen:dot(x, y, r, tone)
    local p = self:at{ x, y }
    self.ink:disc(p[1], p[2], max(0.7, r * self.size), tone or 0)
end

-- A white shape. Its line is thin towards the light at the top left and strong away from it.
function Pen:body(shape)
    self:solid(shape, 255)
    local on_paper, area = {}, 0
    for i, p in ipairs(shape) do on_paper[i] = self:at(p) end
    for i, p in ipairs(on_paper) do
        local q = on_paper[i % #on_paper + 1]
        area = area + p[1] * q[2] - q[1] * p[2]
    end
    local thin, thick = max(0.85, 0.026 * self.size), max(1.4, 0.058 * self.size)
    for i, p in ipairs(on_paper) do
        local q = on_paper[i % #on_paper + 1]
        local dx, dy = q[1] - p[1], q[2] - p[2]
        local long = sqrt(dx * dx + dy * dy)
        if long > 0 then
            local away = (dy * 0.8 - dx * 0.6) / long * (area > 0 and 1 or -1)
            self.ink:line(p[1], p[2], q[1], q[2], thin + (thick - thin) * max(0, away))
        end
    end
end

-- A stroke with its thickness at the beginning, in the middle and at the end.
function Pen:stroke(line, from, middle, to, tone)
    to = to or from
    for i = 1, #line - 1 do
        local t = (i - 0.5) / (#line - 1)
        local tip = t < 0.5 and from or to
        local p, q = self:at(line[i]), self:at(line[i + 1])
        self.ink:line(p[1], p[2], q[1], q[2], max(0.8, (tip + (middle - tip) * sin(t * pi)) * self.size), tone)
    end
end

function Pen:line(...) self:stroke(points{ ... }, 0.03, 0.03) end

local function emblem(kind, turn, draw)
    Emblems[kind] = function(ink, x, y, size)
        local tracer = setmetatable({ ink = ink, box = { x, y, x, y } }, Tracer)
        draw(setmetatable({ ink = tracer, x = x, y = y, size = size, cos = cos(turn), sin = sin(turn) }, Pen))
        return tracer.box
    end
end

local BOTH = { -1, 1 } -- left and right

emblem("crime", 0.5, function(pen) -- a stiletto
    pen:body(points{ 0, 0.52, -0.055, -0.1, 0.055, -0.1 })
    pen:solid(points{ 0, 0.52, 0, -0.1, 0.055, -0.1 })
    pen:stroke(curve{ -0.2, -0.17, -0.1, -0.115, 0, -0.105, 0.1, -0.115, 0.2, -0.17 }, 0.03, 0.06)
    for _, side in ipairs(BOTH) do pen:dot(side * 0.2, -0.175, 0.035) end
    pen:stroke(points{ 0, -0.12, 0, -0.24, 0, -0.38 }, 0.04, 0.085)
    pen:dot(0, -0.43, 0.06)
    pen:dot(-0.012, -0.44, 0.02, 255)
end)

emblem("space", 0, function(pen) -- a planet, its ring behind and in front of it
    pen:stroke(arc(0, 0, 0.56, 0.15, pi, 2 * pi, -0.4), 0.02, 0.03)
    pen:body(circle(0, 0, 0.29))
    pen:solid(curve({ 0.1, -0.27, 0.25, -0.13, 0.285, 0.02, 0.2, 0.19, 0.04, 0.285, 0.13, 0.12, 0.16, -0.08 }, true))
    pen:stroke(arc(0, 0, 0.56, 0.15, pi, 0, -0.4), 0.02, 0.1)
    pen:dot(-0.36, -0.36, 0.03)
    pen:dot(0.4, 0.36, 0.022)
end)

emblem("magic", 0, function(pen) -- a tower out of a fairy tale
    pen:body(points{ -0.13, 0.5, -0.115, -0.02, 0.115, -0.02, 0.13, 0.5 })
    pen:solid(points{ 0.05, 0.5, 0.05, -0.02, 0.115, -0.02, 0.13, 0.5 })
    pen:body(points{ -0.17, 0.02, -0.17, -0.08, 0.17, -0.08, 0.17, 0.02 })
    pen:body(curve{ -0.22, -0.08, -0.09, -0.2, 0, -0.44, 0.09, -0.2, 0.22, -0.08 })
    pen:solid(curve{ 0.02, -0.08, 0.03, -0.25, 0, -0.44, 0.09, -0.2, 0.22, -0.08 })
    pen:line(0, -0.42, 0, -0.58)
    pen:solid(curve{ 0, -0.58, 0.1, -0.6, 0.22, -0.55, 0.12, -0.52, 0, -0.5 })
    pen:solid(points{ -0.065, 0.27, -0.065, 0.17, -0.035, 0.13, -0.005, 0.17, -0.005, 0.27 })
end)

emblem("horror", 0, function(pen) -- a bat
    local half = curve{ 0, -0.1, 0.03, -0.1, 0.06, -0.2, 0.085, -0.06, 0.17, -0.07, 0.27, -0.13, 0.33, -0.27, 0.45, -0.2, 0.54, -0.06, 0.58, 0.14 }
    for _, b in ipairs{ { 0.58, 0.14, 0.4, 0.05, 0.4, 0.17 }, { 0.4, 0.17, 0.27, 0.06, 0.24, 0.19 }, { 0.24, 0.19, 0.12, 0.08, 0.07, 0.19 }, { 0.07, 0.19, 0.04, 0.24, 0, 0.33 } } do -- the skin between two fingers
        for k = 0, 8 do
            local t = k / 8
            local p, q, r = (1 - t) ^ 2, 2 * t * (1 - t), t * t
            half[#half + 1] = { p * b[1] + q * b[3] + r * b[5], p * b[2] + q * b[4] + r * b[6] }
        end
    end
    for i = #half, 1, -1 do half[#half + 1] = { -half[i][1], half[i][2] } end
    pen:solid(half)
end)

emblem("love", 0, function(pen) -- a heart
    local heart = {}
    for k = 0, 47 do
        local a = k * pi / 24
        heart[k + 1] = { sin(a) ^ 3 * 0.44, -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)) / 16 * 0.44 - 0.02 }
    end
    pen:body(heart)
    pen:solid(curve({ 0.14, -0.33, 0.31, -0.34, 0.43, -0.2, 0.38, 0, 0.2, 0.24, 0, 0.42, 0.13, 0.2, 0.26, -0.02, 0.27, -0.2 }, true))
    pen:stroke(curve{ -0.31, -0.12, -0.29, -0.2, -0.2, -0.25 }, 0.02, 0.035)
end)

emblem("adventure", 0, function(pen) -- an anchor
    pen:stroke(arc(0, -0.43, 0.075, 0.075, 0, 2 * pi), 0.035, 0.035)
    pen:stroke(points{ 0, -0.35, 0, 0, 0, 0.46 }, 0.05, 0.075, 0.06)
    pen:stroke(points{ -0.22, -0.25, 0, -0.25, 0.22, -0.25 }, 0.035, 0.06)
    pen:stroke(curve{ -0.38, 0.14, -0.31, 0.32, -0.16, 0.44, 0, 0.49, 0.16, 0.44, 0.31, 0.32, 0.38, 0.14 }, 0.03, 0.1)
    for _, side in ipairs(BOTH) do
        pen:dot(side * 0.23, -0.25, 0.032)
        pen:solid(points{ side * 0.42, 0.03, side * 0.26, 0.19, side * 0.35, 0.2, side * 0.45, 0.24 })
    end
end)

emblem("history", 0, function(pen) -- an hourglass
    pen:body(curve({ -0.24, -0.4, -0.22, -0.2, -0.05, -0.03, -0.05, 0.03, -0.22, 0.2, -0.24, 0.4, 0.24, 0.4, 0.22, 0.2, 0.05, 0.03, 0.05, -0.03, 0.22, -0.2, 0.24, -0.4 }, true))
    pen:solid(curve{ -0.21, 0.4, -0.15, 0.27, 0, 0.18, 0.15, 0.27, 0.21, 0.4 })
    pen:solid(curve{ -0.16, -0.2, 0, -0.17, 0.16, -0.2, 0.06, -0.08, 0, 0, -0.06, -0.08 })
    pen:line(0, 0, 0, 0.2)
    for _, y in ipairs{ -0.45, 0.45 } do pen:stroke(points{ -0.31, y, 0, y, 0.31, y }, 0.07, 0.085) end
end)

emblem("war", 0, function(pen) -- two sabres
    for _, side in ipairs(BOTH) do
        pen:stroke(curve{ side * 0.42, -0.46, side * 0.3, -0.16, side * 0.08, 0.12, side * -0.22, 0.33 }, 0.012, 0.075, 0.06)
        pen:stroke(curve{ side * -0.2, 0.18, side * -0.12, 0.3, side * -0.17, 0.42 }, 0.03, 0.05)
        pen:stroke(points{ side * -0.2, 0.32, side * -0.29, 0.4, side * -0.37, 0.47 }, 0.05, 0.075)
        pen:dot(side * -0.385, 0.48, 0.045)
    end
end)

emblem("travel", 0, function(pen) -- a balloon
    pen:body(curve({ 0, -0.52, 0.21, -0.45, 0.32, -0.26, 0.28, -0.05, 0.1, 0.17, -0.1, 0.17, -0.28, -0.05, -0.32, -0.26, -0.21, -0.45 }, true))
    pen:solid(curve({ 0.02, -0.515, 0.11, -0.4, 0.14, -0.22, 0.11, -0.03, 0.04, 0.17, 0.1, 0.17, 0.28, -0.05, 0.32, -0.26, 0.21, -0.45 }, true))
    pen:stroke(curve{ 0, -0.52, -0.12, -0.38, -0.15, -0.2, -0.11, 0, -0.04, 0.17 }, 0.02, 0.03)
    for _, side in ipairs(BOTH) do pen:line(side * 0.09, 0.18, side * 0.07, 0.36) end
    pen:solid(points{ -0.095, 0.35, 0.095, 0.35, 0.075, 0.5, -0.075, 0.5 })
end)

emblem("children", 0.35, function(pen) -- a kite
    pen:body(points{ 0, -0.52, 0.25, -0.2, 0, 0.2, -0.25, -0.2 })
    pen:solid(points{ 0, -0.52, 0.25, -0.2, 0, -0.2 })
    pen:solid(points{ 0, -0.2, -0.25, -0.2, 0, 0.2 })
    pen:line(0, -0.52, 0, 0.2)
    pen:line(-0.25, -0.2, 0.25, -0.2)
    pen:stroke(curve{ 0, 0.2, 0.07, 0.29, -0.03, 0.38, 0.06, 0.47, 0.18, 0.52 }, 0.025, 0.03)
    for _, bow in ipairs{ { 0.05, 0.29 }, { 0, 0.41 } } do
        local x1, y1, x2, y2 = bow[1] - 0.075, bow[2] - 0.045, bow[1] + 0.075, bow[2] + 0.045
        pen:solid(points{ x1, y1, x2, y2, x2, y1, x1, y2 })
    end
end)

emblem("humour", 0, function(pen) -- a jester's cap
    pen:body(curve{ -0.2, 0.3, -0.2, 0.05, -0.33, -0.12, -0.5, 0.02, -0.42, -0.25, -0.2, -0.32, -0.02, -0.12 })
    pen:solid(curve{ 0.2, 0.3, 0.2, 0.05, 0.33, -0.12, 0.5, 0.02, 0.42, -0.25, 0.2, -0.32, 0.02, -0.12 })
    pen:body(curve{ -0.15, 0.3, -0.13, 0, -0.08, -0.25, 0.05, -0.47, 0.13, -0.2, 0.16, 0.05, 0.15, 0.3 })
    for _, bell in ipairs{ { -0.5, 0.07 }, { 0.5, 0.07 }, { 0.05, -0.5 } } do pen:dot(bell[1], bell[2], 0.055) end
    pen:body(curve({ -0.26, 0.3, 0, 0.25, 0.26, 0.3, 0.26, 0.42, 0, 0.37, -0.26, 0.42 }, true))
end)

emblem("poetry", 0, function(pen) -- a lyre
    for k = -1, 1 do pen:line(k * 0.075, -0.34, k * 0.055, 0.24) end
    for _, side in ipairs(BOTH) do
        pen:stroke(curve{ side * 0.06, 0.32, side * 0.27, 0.2, side * 0.3, -0.02, side * 0.18, -0.24, side * 0.22, -0.44, side * 0.34, -0.46, side * 0.33, -0.36 }, 0.05, 0.085, 0.03)
    end
    pen:stroke(points{ -0.23, -0.34, 0, -0.34, 0.23, -0.34 }, 0.045, 0.045)
    pen:solid(curve({ -0.13, 0.24, 0, 0.21, 0.13, 0.24, 0.09, 0.37, 0, 0.4, -0.09, 0.37 }, true))
    pen:stroke(points{ -0.17, 0.48, 0, 0.46, 0.17, 0.48 }, 0.05, 0.075)
    pen:line(0, 0.38, 0, 0.46)
end)

emblem("lives", 0, function(pen) -- a quill
    pen:body(curve({ 0.4, -0.52, 0.42, -0.3, 0.3, -0.05, 0.1, 0.13, -0.13, 0.22, -0.18, 0.05, -0.08, -0.18, 0.12, -0.39 }, true))
    pen:solid(curve({ 0.4, -0.52, 0.42, -0.3, 0.3, -0.05, 0.1, 0.13, -0.13, 0.22, 0.05, -0.02, 0.24, -0.27 }, true))
    pen:solid(points{ 0.13, 0.13, 0.1, 0.03, 0.2, 0.05 }, 255)
    pen:stroke(curve{ 0.36, -0.46, 0.14, -0.17, -0.12, 0.2, -0.36, 0.5 }, 0.02, 0.05, 0.03)
    pen:solid(points{ -0.2, 0.27, -0.26, 0.33, -0.39, 0.54, -0.22, 0.38 })
end)

emblem("art", 0, function(pen) -- a palette and a brush
    pen:body(curve({ -0.44, 0.06, -0.38, -0.18, -0.14, -0.31, 0.16, -0.29, 0.4, -0.12, 0.42, 0.1, 0.27, 0.17, 0.16, 0.2, 0.17, 0.32, 0.02, 0.4, -0.24, 0.35 }, true))
    for _, paint in ipairs{ { -0.27, 0.05 }, { -0.17, -0.13 }, { 0.04, -0.18 }, { 0.24, -0.08 } } do pen:dot(paint[1], paint[2], 0.055) end
    pen:stroke(arc(-0.06, 0.2, 0.075, 0.055, 0, 2 * pi), 0.03, 0.03)
    pen:stroke(points{ -0.02, 0.17, 0.24, -0.2, 0.44, -0.48 }, 0.1, 0.1)
end)

emblem("nature", -0.5, function(pen) -- a leaf, which leans to the other side than the quill and the kite
    pen:body(curve({ 0, -0.52, 0.17, -0.3, 0.23, -0.05, 0.14, 0.17, 0, 0.29, -0.14, 0.17, -0.23, -0.05, -0.17, -0.3 }, true))
    pen:solid(curve({ 0, -0.52, 0.17, -0.3, 0.23, -0.05, 0.14, 0.17, 0, 0.29, 0.01, 0 }, true))
    for k = 0, 2 do -- its veins, black on the white half and white on the black one
        local low, high, out = 0.18 - k * 0.17, 0.05 - k * 0.16, 0.15 - k * 0.02
        pen:stroke(points{ 0, low, -out, high }, 0.025, 0.025)
        pen:stroke(points{ 0.02, low, out, high }, 0.03, 0.03, 0.03, 255)
    end
    pen:stroke(curve{ 0, -0.45, 0, 0, 0, 0.3, -0.05, 0.52 }, 0.02, 0.045)
end)

emblem("science", 0, function(pen) -- a flask
    pen:body(curve{ -0.075, -0.42, -0.075, -0.12, -0.24, 0.02, -0.31, 0.2, -0.22, 0.41, 0, 0.49, 0.22, 0.41, 0.31, 0.2, 0.24, 0.02, 0.075, -0.12, 0.075, -0.42 })
    pen:solid(curve({ -0.3, 0.17, -0.15, 0.21, 0, 0.16, 0.15, 0.13, 0.3, 0.17, 0.22, 0.41, 0, 0.49, -0.22, 0.41 }, true))
    pen:stroke(points{ -0.13, -0.45, 0, -0.45, 0.13, -0.45 }, 0.06, 0.07)
    pen:dot(-0.08, 0.3, 0.035, 255)
    pen:dot(0.06, 0.24, 0.024, 255)
    pen:dot(0.02, 0.04, 0.03)
end)

emblem("technology", 0, function(pen) -- a cogwheel
    local wheel = {}
    for k = 0, 7 do
        for _, corner in ipairs{ { -0.31, 0.33 }, { -0.19, 0.46 }, { 0.19, 0.46 }, { 0.31, 0.33 } } do
            local a = k * pi / 4 + corner[1]
            wheel[#wheel + 1] = { cos(a) * corner[2], sin(a) * corner[2] }
        end
    end
    pen:body(wheel)
    local shadow = arc(0, 0, 0.24, 0.24, -1.1, 2)
    for _, p in ipairs(arc(0, 0, 0.31, 0.31, 2, -1.1)) do shadow[#shadow + 1] = p end
    pen:solid(shadow)
    pen:body(circle(0, 0, 0.13))
end)

emblem("thought", 0, function(pen) -- a candle
    pen:body(points{ -0.085, 0.34, -0.085, -0.12, 0.085, -0.12, 0.085, 0.34 })
    pen:solid(points{ 0.03, 0.34, 0.03, -0.12, 0.085, -0.12, 0.085, 0.34 })
    pen:line(0, -0.12, 0, -0.2)
    pen:body(curve({ 0, -0.52, 0.085, -0.32, 0.055, -0.2, 0, -0.17, -0.055, -0.2, -0.085, -0.32 }, true))
    pen:body(curve({ -0.31, 0.32, 0, 0.36, 0.31, 0.32, 0.2, 0.46, 0, 0.49, -0.2, 0.46 }, true))
    pen:stroke(arc(0.35, 0.36, 0.075, 0.075, -2.4, 2.2), 0.03, 0.045)
    for _, side in ipairs(BOTH) do
        pen:line(side * 0.17, -0.34, side * 0.27, -0.36)
        pen:line(side * 0.15, -0.46, side * 0.22, -0.54)
    end
end)

emblem("society", 0, function(pen) -- a pair of scales
    pen:stroke(points{ 0, -0.44, 0, 0, 0, 0.44 }, 0.04, 0.06, 0.06)
    pen:stroke(curve{ -0.38, -0.28, -0.2, -0.36, 0, -0.33, 0.2, -0.36, 0.38, -0.28 }, 0.025, 0.055)
    pen:dot(0, -0.47, 0.045)
    pen:stroke(points{ -0.2, 0.47, 0, 0.45, 0.2, 0.47 }, 0.06, 0.08)
    for _, side in ipairs(BOTH) do
        local x = side * 0.36
        pen:line(x, -0.28, x - 0.15, 0.1)
        pen:line(x, -0.28, x + 0.15, 0.1)
        pen:solid(curve{ x - 0.18, 0.09, x + 0.18, 0.09, x + 0.1, 0.19, x - 0.1, 0.19 })
    end
end)

emblem("western", 0, function(pen) -- a horseshoe
    local shoe = curve{ -0.2, 0.46, -0.31, 0.22, -0.37, -0.08, -0.25, -0.38, 0, -0.48, 0.25, -0.38, 0.37, -0.08, 0.31, 0.22, 0.2, 0.46 }
    for _, p in ipairs(curve{ 0.08, 0.42, 0.17, 0.18, 0.21, -0.06, 0.14, -0.25, 0, -0.32, -0.14, -0.25, -0.21, -0.06, -0.17, 0.18, -0.08, 0.42 }) do shoe[#shoe + 1] = p end
    pen:body(shoe)
    for _, side in ipairs(BOTH) do
        for _, nail in ipairs{ { 0.2, 0.3 }, { 0.27, 0.08 }, { 0.27, -0.15 }, { 0.15, -0.34 } } do pen:dot(side * nail[1], nail[2], 0.03) end
    end
end)

return Emblems
