-- The chart as a card, for the home screens that some plugins put in the place of KOReader's list of files.
-- They build all their cards anew whenever a book is closed, so a card never draws while it is built: it shows the picture from last time,
-- and a new one is drawn in the background if something was read or switched since.
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local LuaSettings = require("luasettings")
local Painter = require("portolan/painter")
local Quietly = require("portolan/quietly")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local _ = require("gettext")

local Card = InputContainer:extend{
    w = nil, h = nil,
    redraw = nil,  -- function(): the home screen draws this card again. Nothing where there is only a name: in a list of cards, or where a chart has no room
    on_tap = nil,  -- function(), or nothing where the home screen looks after taps
    painted = nil, -- what it has shown last: see Card.last
}

local MONTH = 30 * 24 * 60 * 60
local folder = DataStorage:getFullDataDir() .. "/portolan"
local notes          -- for each size: what the picture shows (mark), when it was drawn (time), and where the red tents stand (weeks) or that there is no book (weeks = false)
local cards = {}     -- for each size: { mark, picture }
local on_screen = setmetatable({}, { __mode = "k" }) -- the cards that were painted and not closed since. Whatever a card holds may lead back to it, so it stands in the card, not here

local function name_of(w, h) return ("%dx%d"):format(w, h) end
local function file_of(size) return folder .. "/card-" .. size .. ".png" end

local function kept(w, h)
    local size = name_of(w, h)
    if not cards[size] then
        notes = notes or LuaSettings:open(folder .. "/cards.lua")
        local note, picture = notes:readSetting(size), nil
        if note then picture = note.weeks and Painter.load(file_of(size), w, h, note.weeks) end -- false without a book, nil if the file is gone
        cards[size] = { mark = picture ~= nil and note.mark or nil, picture = picture }
    end
    return cards[size]
end

-- The picture from last time, false if there was no book to draw, "failed", or nil if there is nothing yet.
function Card.last(w, h) return kept(w, h).picture end

-- Keeps the picture for the next start. A size that nobody has asked for in a month belongs to a card that was moved or removed.
local function keep(size, mark, picture, pause)
    lfs.mkdir(folder)
    local fresh = folder .. "/new-card.png"
    if picture and not (Painter.save({ picture = picture.picture, weeks = {} }, fresh, pause) and os.rename(fresh, file_of(size))) then
        return logger.warn("Portolan: the card could not be saved")
    end
    for other, note in pairs(notes.data) do
        if type(note) == "table" and os.time() - (note.time or 0) > MONTH then
            notes:delSetting(other)
            os.remove(file_of(other))
        end
    end
    notes:saveSetting(size, { mark = mark, time = os.time(), weeks = picture and picture.weeks or false }):flush()
end

-- The home screens draw their cards of this size again. One that fails must not keep the others from it.
local function tell(w, h)
    UIManager:nextTick(function()
        local redraws = {} -- first all, for a home screen may paint new cards at once
        for card in pairs(on_screen) do if card.w == w and card.h == h then redraws[card.redraw] = true end end
        for redraw in pairs(redraws) do
            local ok, err = pcall(redraw)
            if not ok then logger.warn("Portolan: a home screen could not draw its card again:", err) end
        end
    end)
end

-- Returns at once. If the picture is out of date, a new one is drawn in the background, and then the cards on the screen are drawn again.
-- source: mark() says what a picture would show now, draw(w, h, pause) returns a chart, or nil without a book.
function Card.freshen(w, h, source)
    local size = name_of(w, h)
    Quietly.run("card " .. size, function(pause)
        local card = kept(w, h)
        local before = card.picture
        local ok, err = pcall(function()
            local mark = os.date("%Y-%m-%d ") .. source.mark() -- once a day anyway: a book may have been marked as finished
            if card.mark == mark then return end
            card.mark = mark -- now, so what can't be drawn isn't tried again before something changes
            local map = source.draw(w, h, pause)
            card.picture = map and { ink = map.ink, picture = map.picture, weeks = map.weeks } or false
            keep(size, mark, card.picture, pause)
        end)
        if not ok then
            logger.warn("Portolan: the card could not be drawn:", err)
            card.picture = card.picture or "failed"
        end
        if card.picture ~= before then tell(w, h) end
    end)
end

-- The same for all cards on the screen.
function Card.freshen_all(source)
    local sizes = {}
    for card in pairs(on_screen) do sizes[name_of(card.w, card.h)] = card end
    for _, card in pairs(sizes) do Card.freshen(card.w, card.h, source) end
end

function Card:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.w, h = self.h }
    if self.on_tap and Device:isTouchDevice() then
        self.ges_events = { TapCard = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } } }
    end
end

function Card:onTapCard()
    self.on_tap()
    return true
end

function Card:getSize() return Geom:new{ w = self.w, h = self.h } end

function Card:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    if self.redraw then on_screen[self] = true end
    self.painted = Card.last(self.w, self.h)
    if type(self.painted) == "table" then return Painter.show(self.painted, bb, x, y) end
    bb:paintRect(x, y, self.w, self.h, Blitbuffer.COLOR_WHITE)
    local text = TextBoxWidget:new{
        text = not self.redraw and _("Chart of the books read") or self.painted == false and _("There is no book to draw yet.")
            or self.painted == "failed" and _("The chart could not be drawn.") or _("Drawing the chart…"),
        face = Font:getFace("cfont", 16), width = math.floor(self.w * 0.9), alignment = "center",
    }
    local size = text:getSize()
    if size.h <= self.h then text:paintTo(bb, x + math.floor((self.w - size.w) / 2), y + math.floor((self.h - size.h) / 2)) end
    text:free()
end

-- Some home screens close what they no longer show, others only free it.
function Card:free() on_screen[self] = nil end
function Card:onCloseWidget() self:free() end

return Card
