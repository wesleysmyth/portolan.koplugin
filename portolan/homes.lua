-- Offers the chart to the home screens of other plugins, in the ways they have for that. It is their reader who puts it there, in their settings.
--   Simple UI  https://github.com/doctorhetfield-cmd/simpleui.koplugin (modules/sui_moduleregistry.lua)
--   ZenOS      https://github.com/xZenLabs/zen-os (README, "Plugin integration")
--   Bookshelf  https://github.com/AndyHazz/bookshelf.koplugin (micromodules/README.md), which looks into bookshelf_modules/ by itself
local Card = require("portolan/card")
local Screen = require("device").screen
local logger = require("logger")
local _ = require("gettext")

local Homes = {}

local ID = "portolan_chart"
local HIGH = 0.56 -- of the width, where a card may choose its height

local plugin        -- Portolan as it runs now: KOReader starts plugins again for each book and each return to the files
local registry, zen -- where the card is known by now

local source = {
    mark = function() return plugin:card_mark() end,
    draw = function(w, h, pause) return plugin:draw_card(w, h, pause) end,
}

local function open_chart() plugin:onShowPortolan() end

local function card(w, h, redraw, on_tap)
    w, h = math.floor(w), math.floor(h)
    if not plugin:has_room_on_card(w, h) then return Card:new{ w = w, h = h, on_tap = on_tap } end -- only a name, for the tap
    Card.freshen(w, h, source)
    return Card:new{ w = w, h = h, redraw = redraw, on_tap = on_tap }
end

local function offer_simple_ui()
    local found, theirs = pcall(require, "modules/moduleregistry")
    if not found or type(theirs) ~= "table" or not theirs.register or theirs == registry then return end
    local function redraw()
        local screens = package.loaded["engines/sui_screen_engine"]
        if screens and screens.refreshAllLiveImmediate then screens.refreshAllLiveImmediate(true) end
    end
    theirs.register{
        id = ID, name = _("Portolan: chart of the books read"), category = "stats", enabled_key = ID .. "_enabled", default_on = false,
        has_covers = true, -- it is a picture, and a screen with colours has to refresh it as one
        build = function(w)
            local built = card(w, w * HIGH, redraw, open_chart)
            local with_keys, focus = pcall(require, "engines/sui_focus")
            if with_keys and type(focus) == "table" and focus.stop then focus.stop(built, { id = ID, on_select = open_chart }) end
            return built
        end,
        getHeight = function() return math.floor(Screen:getWidth() * HIGH) end,
        onResume = function(shown) -- the screen comes back as it was
            if not shown.redraw then return false end
            Card.freshen(shown.w, shown.h, source)
            return shown.painted ~= Card.last(shown.w, shown.h)
        end,
    }
    registry = theirs
end

local function offer_zen()
    local register = rawget(_G, "__ZENOS_REGISTER_HOME_ITEM") or rawget(_G, "__ZEN_UI_REGISTER_HOME_ITEM")
    if not register or register == zen then return end
    local function add() -- being registered again is what makes it draw its page again
        register(ID, function(ctx)
            if ctx.setWidgetActions then ctx.setWidgetActions{ activate = open_chart } end -- for keys
            return card(ctx.width, ctx.height, add, open_chart)
        end, { label = _("Portolan: chart of the books read"), size = "l" })
    end
    zen = register
    add()
end

-- What bookshelf_modules/portolan_chart.lua returns.
function Homes.bookshelf()
    return {
        key = ID, title = _("Chart of the books read"), summary = _("From KOReader's reading statistics. Works offline."),
        self_sized = true, min_w = 2, start_w = 4, start_h = 2,
        available = function() return plugin ~= nil end,
        render = function(ctx)
            local w, h = ctx.width, ctx.height or math.min(ctx.width * HIGH, ctx.max_height or math.huge)
            if ctx.preview then return Card:new{ w = math.floor(w), h = math.floor(h) } end
            return card(w, h, ctx.refresh or function() end)
        end,
        on_tap = open_chart,
    }
end

-- Called for each new Portolan, and when a home screen says that it is ready.
function Homes.offer(portolan)
    plugin = portolan
    for name, offer in pairs{ ["Simple UI"] = offer_simple_ui, ZenOS = offer_zen } do
        local ok, err = pcall(offer)
        if not ok then logger.warn("Portolan: no card for", name, err) end
    end
end

-- After reading, and after a change to what the chart shows. Not every home screen builds its cards again by itself.
function Homes.freshen() Card.freshen_all(source) end

return Homes
