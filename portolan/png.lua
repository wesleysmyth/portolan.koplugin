-- Packs a grey picture as a PNG, a few rows at a time. KOReader's own writer does it in one go, which on a large screen
-- takes longer than all the drawing, and nobody can turn a page meanwhile.
-- A drawing repeats the point before or the point above nearly everywhere, so these two are the only matches it looks for.
local bit, ffi = require("bit"), require("ffi")
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift

local Png = {}

local ROWS = 8 -- packed between two pauses

local CRC = ffi.new("int32_t[256]") -- signed, as LuaJIT's bit operations return it
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do c = bxor(rshift(c, 1), band(c, 1) * 0xEDB88320) end
    CRC[i] = c
end

local function big_endian(v) return string.char(band(rshift(v, 24), 255), band(rshift(v, 16), 255), band(rshift(v, 8), 255), band(v, 255)) end

local function chunk(name, data)
    local body, c = name .. data, 0xFFFFFFFF
    for i = 1, #body do c = bxor(CRC[band(bxor(c, body:byte(i)), 255)], rshift(c, 8)) end
    return big_endian(#data) .. body .. big_endian(bit.bnot(c))
end

-- The fixed code of deflate. Its codes are sent from their highest bit, everything else from the lowest, so they are stored turned around.
local function turned(code, bits)
    local v = 0
    for _ = 1, bits do v, code = bor(lshift(v, 1), band(code, 1)), rshift(code, 1) end
    return v
end

local function symbol(s)
    if s < 144 then return turned(0x30 + s, 8), 8 elseif s < 256 then return turned(0x190 + s - 144, 9), 9
    elseif s < 280 then return turned(s - 256, 7), 7 else return turned(0xC0 + s - 280, 8), 8 end
end

local TONE, TONE_BITS = ffi.new("uint32_t[256]"), ffi.new("uint8_t[256]")
for v = 0, 255 do TONE[v], TONE_BITS[v] = symbol(v) end

local LONGEST = 258
local LENGTH, LENGTH_BITS = ffi.new("uint32_t[?]", LONGEST + 1), ffi.new("uint8_t[?]", LONGEST + 1)
do
    local length = 3
    for s = 257, 284 do
        local code, bits = symbol(s)
        local extra = s < 265 and 0 or rshift(s - 261, 2)
        for more = 0, lshift(1, extra) - 1 do
            LENGTH[length], LENGTH_BITS[length] = bor(code, lshift(more, bits)), bits + extra
            length = length + 1
        end
    end
    LENGTH[LONGEST], LENGTH_BITS[LONGEST] = symbol(285)
end

local function distance(d)
    if d <= 4 then return turned(d - 1, 5), 5 end
    local extra = 1
    while d > lshift(4, extra) do extra = extra + 1 end
    local half = d > lshift(3, extra) and 1 or 0
    return bor(turned(2 * extra + 2 + half, 5), lshift(d - 1 - lshift(2 + half, extra), 5)), 5 + extra
end

-- px holds h rows of w bytes, from 0 (black) to 255 (white), each row stride bytes after the one before. With a palette the bytes are numbers of colours in it instead,
-- 256 times red, green and blue. Returns the file as a string.
function Png.encode(px, w, h, stride, pause, palette)
    local file = { "\137PNG\r\n\26\n", chunk("IHDR", big_endian(w) .. big_endian(h) .. (palette and "\8\3\0\0\0" or "\8\0\0\0\0")), palette and chunk("PLTE", palette) }
    local size = w + 1 -- a row starts with the number of its filter: 0, none
    local row, above = ffi.new("uint8_t[?]", size), ffi.new("uint8_t[?]", size)
    local out, n, hold, held = ffi.new("uint8_t[?]", size * ROWS * 9 / 8 + 16), 0, 0, 0
    local function put(v, bits)
        hold, held = bor(hold, lshift(v, held)), held + bits
        while held >= 8 do out[n], n, hold, held = band(hold, 255), n + 1, rshift(hold, 8), held - 8 end
    end
    local up_code, up_bits = distance(size)
    local a, b = 1, 0
    put(0x0178, 16)
    put(3, 3) -- one block with the fixed code, and it is the last
    for y = 0, h - 1 do
        row, above = above, row
        ffi.copy(row + 1, px + y * stride, w)
        local x = 0
        while x < size do
            local tone, most = row[x], math.min(LONGEST, size - x)
            local left, up = 0, 0
            if x > 0 and row[x - 1] == tone then
                repeat left = left + 1 until left == most or row[x + left] ~= tone
            end
            if y > 0 and left < most then
                while up < most and row[x + up] == above[x + up] do up = up + 1 end
            end
            if left >= 3 and left >= up then put(LENGTH[left], LENGTH_BITS[left]); put(0, 5); x = x + left
            elseif up >= 3 then put(LENGTH[up], LENGTH_BITS[up]); put(up_code, up_bits); x = x + up
            else put(TONE[tone], TONE_BITS[tone]); x = x + 1 end
        end
        for i = 0, size - 1 do a = a + row[i]; b = b + a end
        a, b = a % 65521, b % 65521
        if y == h - 1 then
            put(0, 7) -- the end of the block
            put(0, band(-held, 7))
            file[#file + 1] = chunk("IDAT", ffi.string(out, n) .. big_endian(b * 65536 + a))
        elseif y % ROWS == ROWS - 1 then
            file[#file + 1] = chunk("IDAT", ffi.string(out, n))
            n = 0
            if pause then pause() end
        end
    end
    file[#file + 1] = chunk("IEND", "")
    return table.concat(file)
end

return Png
