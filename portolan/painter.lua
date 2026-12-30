-- Puts a chart and its letters together as a picture, with KOReader's fonts.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local RenderImage = require("ui/renderimage")
local TextWidget = require("ui/widget/textwidget")
local Chart = require("portolan/chart")
local Png = require("portolan/png")
local Red = require("portolan/red")
local ffi = require("ffi")

local Screen = Device.screen

local Painter = { ADDRESS = "wesleysmyth.github.io/portolan.koplugin" } -- the same line as on pictures from the web page
local FILES = { name = "NotoSerif-Italic.ttf", title = "NotoSerif-BoldItalic.ttf" }

-- KOReader scales font sizes to the screen. The chart counts in points of the screen, so this undoes the scaling.
local function face(style, px)
    local scale = Screen:scaleBySize(100000) / 100000
    return Font:getFace(FILES[style], (px - 0.5) / scale)
end

local function letters(text, px, style) return TextWidget:new{ text = text, face = face(style, px), padding = 0 } end

local function write(picture, t)
    local widget = letters(t.text, t.px, t.style)
    widget:paintTo(picture, math.floor(t.x - widget:getSize().w / 2 + 0.5), math.floor(t.y + t.px * 0.8 + 0.5) - widget:getBaseline())
    widget:free()
end

local function measurer()
    local known = {}
    return function(text, px, style)
        local key = style .. px .. text
        if not known[key] then
            local widget = letters(text, px, style)
            known[key] = widget:getSize().w
            widget:free()
        end
        return known[key]
    end
end

-- Returns the chart, which knows where each book lies, with its picture in grey.
function Painter.paint(sheet, w, h, pause)
    local map = Chart.draw{ sheet = sheet, w = w, h = h, measure = measurer(), pause = pause }
    local picture = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8, map.ink.px, w)
    for _, t in ipairs(map.texts) do
        write(picture, t)
        if pause then pause() end
    end
    map.picture = picture -- it paints on the memory of map.ink, so both have to live equally long
    return map
end

-- Puts a chart on the screen.
function Painter.show(map, screen, x, y)
    local w, h = math.min(map.ink.w, screen:getWidth() - x), math.min(map.ink.h, screen:getHeight() - y)
    screen:blitFrom(map.picture, x, y, 0, 0, w, h)
    if not Screen:isColorEnabled() then return end
    local swapped = Device:hasBGRFrameBuffer() -- KOReader decodes pictures for such a screen with red and blue swapped, so nothing swaps them later
    local night = Screen.night_mode -- then all colours are turned into their opposites on the way to the glass, and red would arrive as cyan
    Red.each(map.weeks, w, h, function(px, py)
        if x + px < 0 or y + py < 0 then return end
        local tone = map.ink.px[py * map.ink.w + px]
        local r, g, b = Red.of(night and 255 - tone or tone)
        if night then r, g, b = 255 - r, 255 - g, 255 - b end
        if swapped then r, b = b, r end
        screen:setPixel(x + px, y + py, Blitbuffer.ColorRGB32(r, g, b, 0xFF))
    end)
end

-- Returns a copy with the address of the web page in the lower frame, for a picture that leaves the device.
local function with_address(picture)
    local copy, w, h = picture:copy(), picture:getWidth(), picture:getHeight()
    local mark = Chart.imprint(w, h, Painter.ADDRESS, measurer())
    local x1, y1, x2, y2 = unpack(mark.gap)
    copy:paintRect(x1, y1, x2 - x1 + 1, y2 - y1 + 1, Blitbuffer.COLOR_WHITE)
    for _, x in ipairs{ x1, x2 - mark.thick + 1 } do copy:paintRect(x, y1, mark.thick, y2 - y1 + 1, Blitbuffer.COLOR_BLACK) end
    write(copy, mark.text)
    return copy
end

-- Saves a chart as a picture and returns whether it worked. It pauses while it packs, never with half a file on the device.
function Painter.save(map, file, pause, addressed)
    local picture = addressed and with_address(map.picture) or map.picture
    local w, h, px, stride, palette = picture:getWidth(), picture:getHeight(), ffi.cast("const uint8_t *", picture.data), picture.stride, nil
    if #map.weeks > 0 and Screen:isColorEnabled() then
        px, palette = Red.numbered(px, w, h, stride, map.weeks, pause)
        stride = w
    end
    local packed = Png.encode(px, w, h, stride, pause, palette)
    local f = io.open(file, "wb")
    if not f then return false end
    local written = f:write(packed)
    local whole = f:close() and written -- what is still in memory gets written when the file is closed, and only then a full device shows
    if not whole then os.remove(file) end
    return whole and true or false
end

-- Reads what save has written without red tents, ready to show, or returns nil. The tents are given back their colour when it is shown.
function Painter.load(file, w, h, weeks)
    local ok, read = pcall(RenderImage.renderImageFile, RenderImage, file, false)
    if not ok or not read or read:getWidth() ~= w or read:getHeight() ~= h then return nil end
    local ink = { w = w, h = h, px = ffi.new("uint8_t[?]", w * h) }
    local picture = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8, ink.px, w)
    picture:blitFrom(read, 0, 0, 0, 0, w, h)
    read:free()
    return { ink = ink, picture = picture, weeks = weeks }
end

return Painter
