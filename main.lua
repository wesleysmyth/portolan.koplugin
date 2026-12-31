--[[--
Portolan: the books you have read, drawn as an old sea chart.

@module koplugin.Portolan
--]]--

local Chart = require("portolan/chart")
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local Dispatcher = require("dispatcher")
local Homes = require("portolan/homes")
local InfoMessage = require("ui/widget/infomessage")
local Logbook = require("portolan/logbook")
local Painter = require("portolan/painter")
local QRMessage = require("ui/widget/qrmessage")
local Quietly = require("portolan/quietly")
local Sample = require("portolan/sample")
local Device = require("device")
local Sleep = require("portolan/sleep")
local Source = require("portolan/source")
local UIManager = require("ui/uimanager")
local View = require("portolan/view")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local util = require("util")
local T = require("ffi/util").template
local _ = require("gettext")

local Screen = Device.screen

local PROJECT = "github.com/wesleysmyth/portolan.koplugin"

local ADDRESSED = "portolan_address"    -- in KOReader's settings; missing means yes
local BY_AUTHOR = "portolan_by_author" -- missing means no
local ROUTE = "portolan_route"         -- missing means no
local KINDS = "portolan_kinds"         -- missing means no
local FLAG_WHEN_DONE = "portolan_flag_when_done" -- missing means no
local OFF_CHART = "portolan_off_chart" -- { [name of a book] = true }, missing means none

local PAPER_DPI = 212 -- of the 6 inch screen for which the chart's letters were made

local Portolan = WidgetContainer:extend{ name = "portolan", is_doc_only = false }

local function no_pause() end

local function by_author() return G_reader_settings:isTrue(BY_AUTHOR) end
local function with_route() return G_reader_settings:isTrue(ROUTE) end
local function with_kinds() return G_reader_settings:isTrue(KINDS) end
local function flag_when_done() return G_reader_settings:isTrue(FLAG_WHEN_DONE) end
local function off_chart() return G_reader_settings:readSetting(OFF_CHART) or {} end

local function names_off_chart()
    local names = {}
    for name in pairs(off_chart()) do names[#names + 1] = name end
    table.sort(names)
    return names
end

-- Makes a new table each time: a drawing in the background goes on with the one it has begun with.
local function set_off_chart(name, is_off)
    local off = {}
    for other in pairs(off_chart()) do off[other] = true end
    off[name] = is_off or nil
    G_reader_settings:saveSetting(OFF_CHART, next(off) and off or nil)
end

-- Changes with every switch and whenever something new was read. Whoever only changes a book's keywords sees that on the sleep screen after the next reading.
local function mark()
    return Source.mark() .. (by_author() and " by author" or "") .. (with_route() and " with route" or "") .. (with_kinds() and " with kinds" or "")
        .. (flag_when_done() and " with flags when done" or "") .. (Screen:isColorEnabled() and " in colour" or "")
        .. (next(off_chart()) and " without " .. table.concat(names_off_chart(), ", ") or "")
end

function Portolan:onDispatcherRegisterActions()
    Dispatcher:registerAction("portolan_show", { category = "none", event = "ShowPortolan", title = _("Portolan: chart of the books read"), general = true })
end

function Portolan:init()
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    if not Sleep.drawn_today() then self:freshen() end
    Homes.offer(self)
end

-- One line with a tick for each book that was taken off the chart. The lines stay until the menu is left, so a wrong tap is no harm.
function Portolan:off_chart_items()
    local items = {}
    for i, name in ipairs(names_off_chart()) do
        local title_and_author = name:gsub("\n$", ""):gsub("\n", ", ")
        items[i] = {
            text = title_and_author,
            checked_func = function() return off_chart()[name] == true end,
            callback = function()
                set_off_chart(name, not off_chart()[name])
                self:changed()
            end,
        }
    end
    return items
end

-- A line of the menu for something that changes the chart, and is off at first.
function Portolan:switch(setting, text, help_text)
    return {
        text = text, help_text = help_text,
        checked_func = function() return G_reader_settings:isTrue(setting) end,
        callback = function()
            G_reader_settings:flipNilOrFalse(setting)
            self:changed()
        end,
    }
end

function Portolan:addToMainMenu(menu_items)
    local items = {
        { text = _("Show the chart"), callback = function() self:onShowPortolan() end },
        { text = _("Show a sample chart"), callback = function() self:show_sample() end },
        self:switch(BY_AUTHOR, _("Keep an author's books together"),
            _("Normally the islands lie in the order in which you read the books. With this switched on, books by the same author are neighbours, and among them the books of a series. The book you read last still comes last.")),
        self:switch(ROUTE, _("Draw the route from book to book"),
            _("A dotted line leads over the sea from island to island, in the order in which you read the books. It keeps that order when an author's books lie together, but then it has to cross the sea more often.")),
        self:switch(KINDS, _("Draw a symbol for each book's genre"),
            _("It stands beside or below the name: a heart for romance, a stiletto for crime, an anchor for adventure and seventeen more. Tap an island to read what its symbol means.\n\nThe genre comes from the book's keywords. There is no symbol if none of them fits, if the book is no longer on the device or in KOReader's history, or if there is no room near its name. You can change the keywords in KOReader, in the information about the book.")),
        self:switch(FLAG_WHEN_DONE, _("Put the flag on finished books"),
            _("Normally a cross marks the books you have finished, and in the others a flag shows how far you got. With this switched on it is the other way round: a flag for every land you have conquered, and the cross marks the spot you have reached.")),
        {
            text = _("Books taken off the chart"),
            help_text = _("To take a book off the chart, tap its island and choose “Take off the chart”. It is listed here from then on. Remove its tick to bring it back.\n\nThe other islands keep their shapes, but not always their places."),
            enabled_func = function() return next(off_chart()) ~= nil end,
            sub_item_table_func = function() return self:off_chart_items() end,
        },
        {
            text = _("Web address on saved pictures"),
            help_text = _("One small line in the lower frame tells whoever sees the picture where it comes from. It is only on pictures you save, never on the chart in KOReader or on the sleep screen."),
            checked_func = function() return G_reader_settings:nilOrTrue(ADDRESSED) end,
            callback = function() G_reader_settings:flipNilOrTrue(ADDRESSED) end,
        },
        { text = _("How to read the chart"), keep_menu_open = true, callback = function() self:explain() end },
        { text = _("About Portolan"), keep_menu_open = true, callback = function() self:about() end },
    }
    for i, line in ipairs(Homes.menu_lines()) do table.insert(items, 1 + i, line) end
    if Device:supportsScreensaver() then -- KOReader hides its own sleep screen settings elsewhere, too
        table.insert(items, 2, {
            text = _("Use as sleep screen"),
            help_text = _("The chart is redrawn in the background after you close a book, and once a day after waking up. KOReader's sleep screen message is switched off for it. Your present sleep screen and the message come back when you switch this off."),
            checked_func = Sleep.is_on,
            callback = function() self:set_sleep_screen(not Sleep.is_on()) end,
        })
    end
    menu_items.portolan = { text = _("Portolan: chart of the books read"), sorting_hint = "tools", sub_item_table = items }
end

function Portolan:sheets(w, h, pause)
    local together, route, kinds, flag, off = by_author(), with_route(), with_kinds(), flag_when_done(), off_chart() -- before the first pause, or the sleep screen's mark would name something else than its picture shows
    local books, days, states = Source.read(self.ui, pause, kinds)
    return Logbook.sheets(Logbook.books(books, days, states, off), Chart.most_books(w, h), together, route, flag)
end

-- Shows a message while something is being worked out.
local function meanwhile(text, work)
    local wait = InfoMessage:new{ text = text }
    UIManager:show(wait)
    UIManager:forceRePaint()
    local ok, result = pcall(work)
    UIManager:close(wait)
    if ok then return result end
    UIManager:show(InfoMessage:new{ icon = "notice-warning", text = T(_("The chart could not be drawn.\n\n%1"), result) })
end

function Portolan:onShowPortolan()
    local view
    local sheets = meanwhile(_("Drawing the chart…"), function()
        local sheets = self:sheets(Screen:getWidth(), Screen:getHeight(), no_pause)
        if #sheets > 0 then
            view = self:viewer(sheets, Logbook.front(sheets))
        end
        return sheets
    end)
    if view then UIManager:show(view) elseif sheets then self:offer_sample() end
    return true
end

-- Not called "view": inside a book KOReader puts its own page view under that name.
function Portolan:viewer(sheets, at, is_sample)
    local view
    view = View:new{
        sheets = sheets, at = at,
        on_save = function(map, sheet) self:save_picture(map, sheet) end,
        on_open = function(file) if self.ui.document then self.ui:switchDocument(file) else self.ui:openFile(file) end end,
        on_take_off = not is_sample and function(book) self:offer_to_take_off(book, view) end or nil,
        sleep = not is_sample and Device:supportsScreensaver() and { is_on = Sleep.is_on, set = function(on) self:set_sleep_screen(on) end } or nil,
    }
    return view
end

-- Asks first: drawing takes a while, and nobody should think that this deletes the book.
function Portolan:offer_to_take_off(book, view)
    UIManager:show(ConfirmBox:new{
        text = T(_("Take this book off the chart?\n\n%1\n\nNothing is deleted: the book and its reading statistics stay as they are. To bring it back, look in the menu of Portolan under “Books taken off the chart”."), book.title),
        ok_text = _("Take off"),
        ok_callback = function() UIManager:nextTick(function() self:take_off(book, view) end) end, -- KOReader closes the question only after this
    })
end

function Portolan:take_off(book, view)
    set_off_chart(book.name, true)
    local sheets = meanwhile(_("Drawing the chart…"), function()
        local sheets = self:sheets(Screen:getWidth(), Screen:getHeight(), no_pause)
        if #sheets > 0 then view:draw(sheets, Logbook.instead(sheets, view.sheets[view.at])) end
        return sheets
    end)
    if sheets and #sheets == 0 then -- that was the only book
        Sleep.switch_off()
        view:onClose()
        self:offer_sample()
    end
    self:changed()
end

function Portolan:offer_sample()
    UIManager:show(ConfirmBox:new{
        text = next(off_chart()) and _("There is no book to draw.\n\nTo bring back the ones you took off the chart, look in the menu of Portolan under “Books taken off the chart”.\n\nOther books get an island after ten minutes of reading, if KOReader's reading statistics are switched on.")
            or _("There is no book to draw yet.\n\nThe chart is made from KOReader's reading statistics, so those have to be switched on. A book gets its island after ten minutes of reading."),
        ok_text = _("Show a sample"),
        ok_callback = function() self:show_sample() end,
    })
end

function Portolan:show_sample()
    local view = meanwhile(_("Drawing the chart…"), function()
        local sheets = Logbook.sheets(Logbook.books(Sample.tables(tonumber(os.date("%Y")), with_kinds())), Chart.most_books(Screen:getWidth(), Screen:getHeight()), by_author(), with_route(), flag_when_done())
        return self:viewer(sheets, 1, true)
    end)
    if view then UIManager:show(view) end
end

function Portolan:explain()
    local tents = Screen:isColorEnabled() and _("Small empty tent: a day, large red tent: a week") or _("Small empty tent: a day, large filled tent: a week")
    local signs = flag_when_done() and _("Flag: finished\nCross: this is how far you got") or _("Cross: finished\nFlag: this is how far you got")
    UIManager:show(InfoMessage:new{
        show_icon = false,
        text = T(_([[Each island is a book. More pages make a larger island. Its shape belongs to that title and author and never changes.

Dotted line: your way through the book, and at sea the route to the next one
%1
%2
Dashed coast: not read yet
Ship: the book you are reading now
Wreck: a book you put on hold
Symbol near a name: the genre

Books by the same author share a landscape.

Tap an island to see its book or to take it off the chart. Tap the sea to save the picture and for everything else. Swipe for other years.]]), tents, signs),
    })
end

function Portolan:about()
    UIManager:show(ConfirmBox:new{
        icon = "notice-info",
        text = T(_("Portolan %1\n\nHelp, the code, and the place for problems and photos of your screen:\n%2\n\nYour chart in a browser, also without KOReader:\n%3"), self.version, PROJECT, Painter.ADDRESS),
        ok_text = _("Show a QR code"),
        ok_callback = function()
            UIManager:show(QRMessage:new{ text = "https://" .. PROJECT, width = Screen:getWidth(), height = Screen:getHeight() })
        end,
        cancel_text = _("Close"),
    })
end

function Portolan:save_picture(map, sheet)
    local folder = G_reader_settings:readSetting("screenshot_dir") or DataStorage:getFullDataDir() .. "/screenshots"
    util.makePath(folder)
    local file = ("%s/Portolan_%s_%s.png"):format(folder:gsub("/$", ""), sheet.year, os.date("%Y-%m-%d_%H%M%S"))
    local saved = Painter.save(map, file, nil, G_reader_settings:nilOrTrue(ADDRESSED))
    UIManager:show(InfoMessage:new{ text = T(saved and _("Saved as\n%1") or _("Could not save\n%1"), file) })
end

-- The sleep screen is upright on every device.
local function paper() local w, h = Screen:getWidth(), Screen:getHeight(); return math.min(w, h), math.max(w, h) end

function Portolan:draw_sleep_screen(pause)
    local drawn = mark()
    local w, h = paper()
    local sheets = self:sheets(w, h, pause)
    if #sheets == 0 then return false end
    local map = Painter.paint(sheets[Logbook.front(sheets)], w, h, pause)
    if not Sleep.save(map, drawn, pause) then error(_("The picture could not be saved. Is there room on the device?"), 0) end
    return true
end

function Portolan:set_sleep_screen(on)
    if not on then return Sleep.switch_off() end
    local drawn = meanwhile(_("Drawing the chart…"), function() return self:draw_sleep_screen(no_pause) end)
    if drawn then
        Sleep.switch_on()
        UIManager:show(InfoMessage:new{ text = _("The chart is your sleep screen now."), timeout = 3 })
    elseif drawn == false then
        self:offer_sample()
    end
end

-- Redraws the sleep screen in the background if something was read or switched since. Once a day anyway: a book may have been marked as finished.
function Portolan:freshen()
    if not Sleep.is_on() then return Sleep.switch_off() end -- somebody picked another one in KOReader
    Quietly.run("sleep screen", function(pause)
        if not Sleep.drawn_today() or Sleep.is_old(mark()) then self:draw_sleep_screen(pause) end
    end)
end

function Portolan:onCloseDocument()
    self:freshen()
    Homes.freshen()
end

-- After a change to what the chart shows. The picture counts as old until a new one is done, for KOReader may be closed before that.
function Portolan:changed()
    Sleep.outdate()
    self:freshen()
    Homes.freshen()
end

Portolan.onColorRenderingUpdate = Portolan.changed -- KOReader's switch for colours. Some devices restart right after it

-- For a home screen, see portolan/homes.lua. The names on a card are as large as those on a page, so a small one has room for a few books only: the newest.
local function on_paper(w, h)
    local smaller = math.min(1, PAPER_DPI / Screen:getDPI())
    return w * smaller, h * smaller
end

-- With fewer than four islands it is no chart any more.
function Portolan:has_room_on_card(w, h) return Chart.most_books(on_paper(w, h)) >= 4 end

function Portolan:draw_card(w, h, pause)
    local wide, high = on_paper(w, h)
    local sheets = self:sheets(wide, high, pause)
    return sheets[1] and Painter.paint(sheets[Logbook.front(sheets)], w, h, pause)
end

Portolan.card_mark = mark

function Portolan:onZenOSReady() Homes.offer(self) end
Portolan.onZenUIReady = Portolan.onZenOSReady -- its former name

function Portolan:onResume()
    if not Sleep.drawn_today() then self:freshen() end
    if not self.ui.document then Homes.freshen() end
end

return Portolan
