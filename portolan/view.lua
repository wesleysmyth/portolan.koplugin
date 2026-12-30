-- Shows the charts on the whole screen: swipe for another sheet, tap an island for its book, tap the sea for the rest.
local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local Kinds = require("portolan/kinds")
local Painter = require("portolan/painter")
local Screen = Device.screen
local UIManager = require("ui/uimanager")
local T = require("ffi/util").template
local _ = require("gettext")

local View = InputContainer:extend{
    sheets = nil,
    at = 1,            -- the sheet on the screen
    covers_fullscreen = true,
    on_save = nil,     -- function(map, sheet)
    on_open = nil,     -- function(file)
    on_take_off = nil, -- function(book), or nothing for a sample
    sleep = nil,       -- the sleep screen's switch: { is_on = function(), set = function(on) }, or nothing for a sample
}

function View:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
            Swipe = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    if Device:hasKeys() then
        self.key_events = {
            Close = { { Device.input.group.Back } },
            Later = { { Device.input.group.PgFwd } },
            Earlier = { { Device.input.group.PgBack } },
        }
    end
    self.dithered = Screen:isColorEnabled() -- KOReader's word for "a picture": without it, an e-ink screen with colours refreshes in grey
    self.map = Painter.paint(self.sheets[self.at], self.dimen.w, self.dimen.h)
end

function View:onShow()
    UIManager:setDirty(self, function() return "full", self.dimen end)
    return true
end

function View:paintTo(bb, x, y) Painter.show(self.map, bb, x, y) end

function View:turn(step)
    if not self.sheets[self.at + step] then return end
    local wait = InfoMessage:new{ text = _("Drawing the chart…") }
    UIManager:show(wait)
    UIManager:forceRePaint()
    self:draw(self.sheets, self.at + step)
    UIManager:close(wait)
end

function View:draw(sheets, at)
    self.map = Painter.paint(sheets[at], self.dimen.w, self.dimen.h)
    self.sheets, self.at = sheets, at
    self:onShow()
end

function View:onLater() self:turn(1); return true end
function View:onEarlier() self:turn(-1); return true end

function View:onSwipe(_, ges)
    if ges.direction == "west" then self:turn(1)
    elseif ges.direction == "east" then self:turn(-1)
    else self:onClose() end
    return true
end

function View:onTap(_, ges)
    local book = self.map.book_at(ges.pos.x, ges.pos.y)
    if book then self:show_book(book) else self:show_choices() end
    return true
end

local function duration(seconds)
    local minutes = math.floor(seconds / 60 + 0.5)
    if minutes < 60 then return T(_("%1 min"), minutes) end
    return T(_("%1 h %2 min"), math.floor(minutes / 60), minutes % 60)
end

function View:show_book(book)
    local state = book.status == "complete" and _("Finished") or book.status == "abandoned" and _("On hold") or T(_("%1 % read"), math.floor(book.read * 100 + 0.5))
    local when = book.days == 1 and T(_("on %1"), book.first_day) or T(_("on %1 days from %2 to %3"), book.days, book.first_day, book.last_day)
    local lines = { book.title }
    if book.author ~= "" then lines[2] = (book.author:gsub("\n", ", ")) end
    lines[#lines + 1] = ""
    lines[#lines + 1] = T(_("%1 pages. Read for %2, %3."), book.pages, duration(book.seconds), when)
    lines[#lines + 1] = state .. "."
    if book.kind then lines[#lines + 1] = T(_("Genre: %1"), _(Kinds.names[book.kind])) end
    local dialog
    local row = { { text = _("Close"), callback = function() UIManager:close(dialog) end } }
    if book.file and self.on_open then
        row[2] = { text = _("Open book"), callback = function()
            UIManager:close(dialog)
            self:onClose()
            self.on_open(book.file)
        end }
    end
    local rows = { row }
    if self.on_take_off then
        table.insert(rows, 1, { { text = _("Take off the chart"), callback = function() UIManager:close(dialog); self.on_take_off(book) end } })
    end
    dialog = ButtonDialog:new{ title = table.concat(lines, "\n"), buttons = rows }
    UIManager:show(dialog)
end

function View:show_choices()
    local dialog
    local function choice(text, act) return { text = text, callback = function() UIManager:close(dialog); act() end } end
    local rows, turns = {}, {}
    local function name(sheet) return sheet.parts > 1 and T("%1 (%2/%3)", sheet.year, sheet.part, sheet.parts) or sheet.year end
    local before, after = self.sheets[self.at - 1], self.sheets[self.at + 1]
    if before then turns[#turns + 1] = choice("◂ " .. name(before), function() self:turn(-1) end) end
    if after then turns[#turns + 1] = choice(name(after) .. " ▸", function() self:turn(1) end) end
    if #turns > 0 then rows[1] = turns end
    rows[#rows + 1] = { choice(_("Save picture"), function() self.on_save(self.map, self.sheets[self.at]) end) }
    if self.sleep then
        local on = self.sleep.is_on()
        rows[#rows + 1] = { choice(on and _("Stop using it as sleep screen") or _("Use as sleep screen"), function() self.sleep.set(not on) end) }
    end
    rows[#rows + 1] = { choice(_("Close chart"), function() self:onClose() end) }
    dialog = ButtonDialog:new{ buttons = rows }
    UIManager:show(dialog)
end

-- The paper no longer fits when the screen is turned.
function View:onScreenResize() self:onClose() end

function View:onClose()
    UIManager:close(self)
    return true
end

function View:onCloseWidget()
    UIManager:setDirty(nil, "full")
end

return View
