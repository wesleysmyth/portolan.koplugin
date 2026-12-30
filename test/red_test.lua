local T = ...
local ffi = require("ffi")
local Ink = require("portolan/ink")
local Red = require("portolan/red")
local Stamps = require("portolan/stamps")

local W, H = 60, 50
local WEEK = { x = 30.4, y = 40.3, size = 16 }

-- One large tent, as the chart draws it.
local function tent(body)
    local ink = Ink.new(W, H)
    Stamps.tent(ink, WEEK.x, WEEK.y, WEEK.size, 2, body or Stamps.WEEK)
    return ink
end

local function brightness(r, g, b) return 0.299 * r + 0.587 * g + 0.114 * b end

T.test("the red is as bright as the grey it stands for, so a colour screen that shows only grey shows the same chart", function()
    for tone = 0, 255 do
        local r, g, b = Red.of(tone)
        T.ok(math.abs(brightness(r, g, b) - tone) < 2.5, ("%d becomes %d, %d, %d"):format(tone, r, g, b))
        T.ok(r >= g and g == b, "that is no red")
    end
    local r, g = Red.of(Stamps.WEEK)
    T.ok(r - g > 150, "one has to see it on a pale colour screen")
end)

T.test("black lines stay black and paper stays white", function()
    T.equal(table.concat({ Red.of(0) }, " "), "0 0 0"); T.equal(table.concat({ Red.of(255) }, " "), "255 255 255")
end)

T.test("the whole body of a tent gets red, and nothing outside it", function()
    local ink, white, inside, n = tent(), tent(255), {}, 0
    Red.each({ WEEK }, W, H, function(x, y) inside[y * W + x] = true; n = n + 1 end)
    T.ok(math.abs(n - 16 * 16 * 1.45) < 25, n .. " points")
    for y = 0, H - 1 do for x = 0, W - 1 do
        local tone = ink.px[y * W + x]
        if inside[y * W + x] then T.ok(tone < 180, ("%d, %d is paper"):format(x, y)) else T.ok(white.px[y * W + x] - tone < 10, ("%d, %d belongs to the body and stays grey"):format(x, y)) end
    end end
end)

T.test("a tent at the edge of the paper is cut off there", function()
    Red.each({ { x = 1, y = 3, size = 9 }, { x = W - 1, y = H + 4, size = 9 } }, W, H, function(x, y) T.ok(x >= 0 and y >= 0 and x < W and y < H, x .. ", " .. y) end)
end)

T.test("a file needs one byte for each point: the grey ones first, then the red ones, and nobody sees the rounding", function()
    local ink = tent()
    local px, palette = Red.numbered(ink.px, W, H, W, { WEEK })
    T.equal(#palette, 768, "colours")
    local inside, reds = {}, 0
    Red.each({ WEEK }, W, H, function(x, y) inside[y * W + x] = true end)
    for i = 0, W * H - 1 do
        local r, g, b = palette:byte(px[i] * 3 + 1, px[i] * 3 + 3)
        local wr, wg, wb = ink.px[i], ink.px[i], ink.px[i]
        if inside[i] then wr, wg, wb = Red.of(ink.px[i]) end
        T.ok(math.abs(r - wr) < 4 and math.abs(g - wg) < 4 and math.abs(b - wb) < 4, ("point %d: %d %d %d"):format(i, r, g, b))
        if not inside[i] and ink.px[i] == 255 then T.equal(r + g + b, 765, "paper") end
        if r > g + 100 then reds = reds + 1 end
    end
    T.ok(reds > 150, reds .. " red points")
    T.equal(ink.px[0], 255, "the chart itself stays as it was")
end)

T.test("a picture with room beside its rows comes out the same", function()
    local ink = tent()
    local wide = ffi.new("uint8_t[?]", (W + 7) * H, 33)
    for y = 0, H - 1 do ffi.copy(wide + y * (W + 7), ink.px + y * W, W) end
    local one, other = Red.numbered(ink.px, W, H, W, { WEEK }), Red.numbered(wide, W, H, W + 7, { WEEK })
    T.ok(ffi.string(one, W * H) == ffi.string(other, W * H), "they differ")
end)
