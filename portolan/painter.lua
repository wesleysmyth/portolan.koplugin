-- Puts a chart and its letters together as a picture, with KOReader's fonts.
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local Screen = require("device").screen
local TextWidget = require("ui/widget/textwidget")
local Chart = require("portolan/chart")
local Png = require("portolan/png")
local ffi = require("ffi")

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

-- Returns a picture to blit or save, and the chart, which knows where each book lies.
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

-- Returns a copy with the address of the web page in the lower frame, for a picture that leaves the device.
function Painter.addressed(picture)
    local copy, w, h = picture:copy(), picture:getWidth(), picture:getHeight()
    local mark = Chart.imprint(w, h, Painter.ADDRESS, measurer())
    local x1, y1, x2, y2 = unpack(mark.gap)
    copy:paintRect(x1, y1, x2 - x1 + 1, y2 - y1 + 1, Blitbuffer.COLOR_WHITE)
    for _, x in ipairs{ x1, x2 - mark.thick + 1 } do copy:paintRect(x, y1, mark.thick, y2 - y1 + 1, Blitbuffer.COLOR_BLACK) end
    write(copy, mark.text)
    return copy
end

-- Saves a picture and returns whether it worked. It pauses while it packs, never with half a file on the device.
function Painter.save(picture, file, pause)
    local packed = Png.encode(ffi.cast("const uint8_t *", picture.data), picture:getWidth(), picture:getHeight(), picture.stride, pause)
    local f = io.open(file, "wb")
    if not f then return false end
    local written = f:write(packed)
    local whole = f:close() and written -- what is still in memory gets written when the file is closed, and only then a full device shows
    if not whole then os.remove(file) end
    return whole and true or false
end

return Painter
