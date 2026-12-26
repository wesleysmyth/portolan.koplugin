-- Puts a chart and its letters together as a picture, with KOReader's fonts.
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local Screen = require("device").screen
local TextWidget = require("ui/widget/textwidget")
local Chart = require("portolan/chart")

local Painter = {}

local FILES = { name = "NotoSerif-Italic.ttf", title = "NotoSerif-BoldItalic.ttf" }

-- KOReader scales font sizes to the screen. The chart counts in points of the screen, so this undoes the scaling.
local function face(style, px)
    local scale = Screen:scaleBySize(100000) / 100000
    return Font:getFace(FILES[style], (px - 0.5) / scale)
end

local function letters(text, px, style) return TextWidget:new{ text = text, face = face(style, px), padding = 0 } end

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
        local widget = letters(t.text, t.px, t.style)
        widget:paintTo(picture, math.floor(t.x - widget:getSize().w / 2 + 0.5), math.floor(t.y + t.px * 0.8 + 0.5) - widget:getBaseline())
        widget:free()
        if pause then pause() end
    end
    map.picture = picture -- it paints on the memory of map.ink, so both have to live equally long
    return map
end

return Painter
