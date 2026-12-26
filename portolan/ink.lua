-- Pen and paper: a sheet of grey bytes and the few strokes a map needs. A shape is a list of { x, y }.
local ffi = require("ffi")
local floor, ceil, max, min, sqrt = math.floor, math.ceil, math.max, math.min, math.sqrt

local Ink = {}
Ink.__index = Ink

function Ink.new(w, h)
    local self = setmetatable({ w = w, h = h, px = ffi.new("uint8_t[?]", w * h) }, Ink)
    ffi.fill(self.px, w * h, 255)
    return self
end

-- Mixes one point towards a tone, from 0 (black) to 255 (white).
function Ink:dot(x, y, strength, tone)
    if strength <= 0 or x < 0 or y < 0 or x >= self.w or y >= self.h then return end
    if strength > 1 then strength = 1 end
    local i = y * self.w + x
    self.px[i] = self.px[i] + ((tone or 0) - self.px[i]) * strength + 0.5
end

function Ink:line(x1, y1, x2, y2, thick, tone, strength)
    local r = thick / 2
    local dx, dy = x2 - x1, y2 - y1
    local len2 = dx * dx + dy * dy
    strength = strength or 1
    if r < 0.5 then strength, r = strength * r * 2, 0.5 end -- a hairline is one point wide and paler
    for y = max(0, floor(min(y1, y2) - r)), min(self.h - 1, ceil(max(y1, y2) + r)) do
        for x = max(0, floor(min(x1, x2) - r)), min(self.w - 1, ceil(max(x1, x2) + r)) do
            local t = len2 > 0 and ((x - x1) * dx + (y - y1) * dy) / len2 or 0
            t = t < 0 and 0 or t > 1 and 1 or t
            local ex, ey = x - x1 - t * dx, y - y1 - t * dy
            local d2 = ex * ex + ey * ey
            if d2 < (r + 0.5) * (r + 0.5) then self:dot(x, y, min(1, r + 0.5 - sqrt(d2)) * strength, tone) end
        end
    end
end

function Ink:path(shape, thick, tone, strength)
    for i = 2, #shape do
        local p, q = shape[i - 1], shape[i]
        self:line(p[1], p[2], q[1], q[2], thick, tone, strength)
    end
end

function Ink:disc(cx, cy, r, tone)
    for y = floor(cy - r), ceil(cy + r) do
        for x = floor(cx - r), ceil(cx + r) do
            local dx, dy = x - cx, y - cy
            self:dot(x, y, r + 0.5 - sqrt(dx * dx + dy * dy), tone)
        end
    end
end

-- A black rectangle, both corners included.
function Ink:bar(x1, y1, x2, y2)
    x1, y1, x2, y2 = max(0, floor(x1 + 0.5)), max(0, floor(y1 + 0.5)), min(self.w - 1, floor(x2 + 0.5)), min(self.h - 1, floor(y2 + 0.5))
    for y = y1, y2 do
        if x2 >= x1 then ffi.fill(self.px + y * self.w + x1, x2 - x1 + 1, 0) end
    end
end

local LAYERS = 4 -- each row is measured at this many heights, which softens flat edges

function Ink:fill(shape, tone)
    local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
    for _, p in ipairs(shape) do x1, y1, x2, y2 = min(x1, p[1]), min(y1, p[2]), max(x2, p[1]), max(y2, p[2]) end
    x1, x2 = max(0, floor(x1)), min(self.w - 1, ceil(x2))
    if x1 > x2 then return end
    local cover = ffi.new("float[?]", x2 - x1 + 1)
    for y = max(0, floor(y1)), min(self.h - 1, ceil(y2)) do
        ffi.fill(cover, ffi.sizeof(cover))
        for layer = 1, LAYERS do
            local level, xs = y - 0.5 + (layer - 0.5) / LAYERS, {}
            local p = shape[#shape]
            for i = 1, #shape do
                local q = shape[i]
                if (p[2] <= level) ~= (q[2] <= level) then
                    xs[#xs + 1] = p[1] + (level - p[2]) / (q[2] - p[2]) * (q[1] - p[1])
                end
                p = q
            end
            table.sort(xs)
            for i = 1, #xs - 1, 2 do
                local a, b = xs[i], xs[i + 1]
                for x = max(x1, floor(a)), min(x2, ceil(b)) do -- a point reaches from x - 0.5 to x + 0.5
                    local part = min(b, x + 0.5) - max(a, x - 0.5)
                    if part > 0 then cover[x - x1] = cover[x - x1] + part / LAYERS end
                end
            end
        end
        for x = x1, x2 do self:dot(x, y, cover[x - x1], tone) end
    end
end

-- An outlined shape: a pale body that hides what is behind it, and a line around it.
function Ink:outline(shape, thick, body)
    self:fill(shape, body or 255)
    self:path(shape, thick)
    local p, q = shape[#shape], shape[1]
    self:line(p[1], p[2], q[1], q[2], thick)
end

return Ink
