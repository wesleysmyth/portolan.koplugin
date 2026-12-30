-- Red for the screens that can show it. The chart itself stays grey: inside the tents of the weeks its tones are turned into red, so black lines stay black and soft edges soft.
local bit, ffi = require("bit"), require("ffi")
local Stamps = require("portolan/stamps")
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local Red = {}

local BODY = Stamps.WEEK
local STRONG, WEAK = 214, 38 -- how much red, and how much green and blue: together as bright as the grey of the tents

-- The colour that stands for a tone, as red, green and blue.
function Red.of(tone)
    local function part(v) return floor((tone <= BODY and v * tone / BODY or v + (255 - v) * (tone - BODY) / (255 - BODY)) + 0.5) end
    local weak = part(WEAK)
    return part(STRONG), weak, weak
end

-- Visits every point of the tents that lies on a paper of w by h.
function Red.each(tents, w, h, visit)
    for _, tent in ipairs(tents) do
        local top = tent.y - tent.size * Stamps.TALL
        for y = max(0, ceil(top)), min(h - 1, floor(tent.y)) do
            local half = (y - top) / Stamps.TALL
            for x = max(0, ceil(tent.x - half)), min(w - 1, floor(tent.x + half)) do visit(x, y) end
        end
    end
end

-- A file keeps one byte for each point, so it takes no longer to pack than a grey one: every second tone, first as grey and then as red.
local PALETTE = {}
for i = 0, 127 do
    local tone = floor(i * 255 / 127 + 0.5)
    PALETTE[i + 1], PALETTE[i + 129] = string.char(tone, tone, tone), string.char(Red.of(tone))
end
PALETTE = table.concat(PALETTE)

-- px holds h rows of w tones, each row stride bytes after the one before. Returns the numbers of the colours, without room between the rows, and the colours.
function Red.numbered(px, w, h, stride, tents, pause)
    local numbers = ffi.new("uint8_t[?]", w * h)
    for y = 0, h - 1 do
        for x = 0, w - 1 do numbers[y * w + x] = bit.rshift(px[y * stride + x], 1) end
        if pause and y % 64 == 63 then pause() end
    end
    Red.each(tents, w, h, function(x, y) numbers[y * w + x] = 128 + bit.rshift(px[y * stride + x], 1) end)
    return numbers, PALETTE
end

return Red
