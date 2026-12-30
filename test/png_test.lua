local T = ...
local ffi, bit = require("ffi"), require("bit")
local Png = require("portolan/png")

-- A reader of its own, straight from the PNG and deflate standards, so the writer isn't checked against itself.
local function number(s, i) local a, b, c, d = s:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end

local function crc(s)
    local c = 0xFFFFFFFF
    for i = 1, #s do
        c = bit.bxor(c, s:byte(i))
        for _ = 1, 8 do c = bit.bxor(bit.rshift(c, 1), bit.band(c, 1) * 0xEDB88320) end
    end
    return bit.bnot(c) % 2 ^ 32
end

local function chunks(file)
    T.equal(file:sub(1, 8), "\137PNG\r\n\26\n", "signature")
    local list, i = {}, 9
    while i <= #file do
        local size = number(file, i)
        local name, data = file:sub(i + 4, i + 7), file:sub(i + 8, i + 7 + size)
        T.equal(number(file, i + 8 + size), crc(name .. data), "checksum of " .. name)
        list[#list + 1] = { name = name, data = data }
        i = i + 12 + size
    end
    return list
end

local function unpacked(z)
    local out, n, at, held, hold = {}, 0, 3, 0, 0
    local function bits(k)
        local v = 0
        for i = 0, k - 1 do
            if held == 0 then hold, held, at = assert(z:byte(at), "the stream ends too early"), 8, at + 1 end
            v, hold, held = v + bit.lshift(hold % 2, i), math.floor(hold / 2), held - 1
        end
        return v
    end
    local function symbol() -- of the fixed code: the first bit read is the highest
        local v = 0
        for _ = 1, 7 do v = v * 2 + bits(1) end
        if v < 24 then return 256 + v end
        v = v * 2 + bits(1)
        if v < 192 then return v - 48 elseif v < 200 then return v - 192 + 280 end
        return v * 2 + bits(1) - 400 + 144
    end
    T.equal((z:byte(1) * 256 + z:byte(2)) % 31, 0, "header of the stream")
    repeat
        local last = bits(1)
        T.equal(bits(2), 1, "kind of block")
        while true do
            local s = symbol()
            if s == 256 then break end
            if s < 256 then n = n + 1; out[n] = s else
                s = s - 257
                local extra = s < 8 and 0 or s == 28 and 0 or math.floor(s / 4) - 1
                local length = s < 8 and s + 3 or s == 28 and 258 or (4 + s % 4) * 2 ^ extra + 3 + bits(extra)
                local d = 0
                for _ = 1, 5 do d = d * 2 + bits(1) end
                extra = d < 4 and 0 or math.floor(d / 2) - 1
                local back = d < 4 and d + 1 or (2 + d % 2) * 2 ^ extra + 1 + bits(extra)
                T.ok(back <= n and back <= 32768, "a match reaches back too far")
                for _ = 1, length do n = n + 1; out[n] = out[n - back] end
            end
        end
    until last == 1
    local a, b = 1, 0
    for i = 1, n do a = (a + out[i]) % 65521; b = (b + a) % 65521 end
    T.equal(number(z, at), b * 65536 + a, "checksum of the stream"); T.equal(at + 3, #z, "end of the stream")
    return out
end

-- Packs a picture, whose points come from tone(x, y), and checks that a reader gets the same points. Returns the file.
local function round_trip(w, h, tone, stride, pause, palette)
    stride = stride or w
    local px = ffi.new("uint8_t[?]", stride * h, 77)
    for y = 0, h - 1 do for x = 0, w - 1 do px[y * stride + x] = tone(x, y) end end
    local file = Png.encode(px, w, h, stride, pause, palette)
    local list, stream = chunks(file), {}
    T.equal(list[1].name, "IHDR", "first chunk"); T.equal(list[#list].name, "IEND", "last chunk")
    T.equal(list[1].data:sub(9), palette and "\8\3\0\0\0" or "\8\0\0\0\0", "kind of picture"); T.equal(number(list[1].data, 1), w, "width"); T.equal(number(list[1].data, 5), h, "height")
    if palette then T.equal(list[2].name, "PLTE", "second chunk"); T.equal(table.remove(list, 2).data, palette, "colours") end
    for i = 2, #list - 1 do T.equal(list[i].name, "IDAT", "chunk"); stream[#stream + 1] = list[i].data end
    local out = unpacked(table.concat(stream))
    T.equal(#out, (w + 1) * h, "bytes")
    for y = 0, h - 1 do
        T.equal(out[y * (w + 1) + 1], 0, "filter of row " .. y)
        for x = 0, w - 1 do if out[y * (w + 1) + x + 2] ~= px[y * stride + x] then error(("point %d, %d differs"):format(x, y)) end end
    end
    return file
end

T.test("a picture comes back point for point: blank, lines, soft edges, noise", function()
    round_trip(300, 90, function() return 255 end)
    round_trip(97, 80, function(x, y) return (x % 9 == 0 or y % 11 == 0) and 0 or 255 end)
    round_trip(120, 70, function(x, y) return (x * y + x) % 256 end)
    math.randomseed(7)
    round_trip(130, 130, function() return math.random(0, 255) end)
end)

-- A match with the point above reaches back one row, and deflate counts distances in steps of 2^n and 3 * 2^n.
T.test("and in any width, from one point to wider than any reader", function()
    local widths = { 1, 2, 258, 259, 1264, 1872, 2480 }
    for n = 1, 10 do for _, step in ipairs{ 2 ^ n, 3 * 2 ^ n } do for w = step - 2, step + 1 do if w > 0 then widths[#widths + 1] = w end end end end
    for _, w in ipairs(widths) do round_trip(w, 5, function(x, y) return x > w / 2 and y > 0 and 255 or x % 7 * 30 end) end
end)

T.test("every length of a run", function()
    for n = 1, 262 do round_trip(270, 2, function(x) return x < n and 200 or x % 2 * 9 end) end
end)

T.test("memory with room beside the picture", function() round_trip(50, 40, function(x, y) return x * y % 256 end, 64) end)

T.test("a picture in colour has its colours in front, and one byte for each point as before", function()
    local palette = {}
    for i = 0, 255 do palette[i + 1] = string.char(i, 255 - i, i % 7) end
    round_trip(120, 70, function(x, y) return (x * y + x) % 256 end, nil, nil, table.concat(palette))
end)

T.test("a drawing gets small", function()
    local file = round_trip(400, 400, function(x, y) local d = math.abs(math.sqrt((x - 200) ^ 2 + (y - 200) ^ 2) - 150); return d < 2 and d * 127 or 255 end)
    T.ok(#file < 400 * 400 / 15, "it takes " .. #file .. " bytes")
    local stripes = round_trip(400, 400, function(x) return x % 5 * 50 end)
    T.ok(#stripes < 400 * 400 / 40, "stripes take " .. #stripes .. " bytes")
end)

-- An e-reader has to be able to turn a page meanwhile, and on a slow one even a few rows take their time.
T.test("it stops for a moment every few rows", function()
    local n = 0
    round_trip(200, 400, function(x) return x % 256 end, nil, function() n = n + 1 end)
    T.ok(n >= 40, "only " .. n .. " pauses in 400 rows")
end)
