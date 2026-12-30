-- The chart as KOReader's sleep screen. KOReader can show any picture file there, so nothing has to be patched:
-- the picture is drawn ahead of time and KOReader's own setting points to it.
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Painter = require("portolan/painter")
local lfs = require("libs/libkoreader-lfs")

local Sleep = {}

local TYPE, PICTURE, MESSAGE = "screensaver_type", "screensaver_document_cover", "screensaver_show_message"
local folder = DataStorage:getFullDataDir() .. "/portolan"
Sleep.file = folder .. "/sleep.png"

local function notes()
    if not Sleep.notes then Sleep.notes = LuaSettings:open(DataStorage:getSettingsDir() .. "/portolan.lua") end
    return Sleep.notes
end

-- KOReader's settings are the only truth: whoever picks another sleep screen there has switched this one off.
function Sleep.is_on()
    return G_reader_settings:readSetting(TYPE) == "document_cover" and G_reader_settings:readSetting(PICTURE) == Sleep.file
end

-- Replaces the picture in one step, so the device never falls asleep with half a file.
function Sleep.save(map, mark, pause)
    lfs.mkdir(folder)
    local fresh = folder .. "/new.png"
    if not Painter.save(map, fresh, pause) or not os.rename(fresh, Sleep.file) then return false end
    notes():saveSetting("mark", mark):saveSetting("day", os.date("%Y-%m-%d")):flush()
    return true
end

-- KOReader's message ("Sleeping") would cover the middle of the chart, so it goes, too.
function Sleep.switch_on()
    if Sleep.is_on() then return end
    Sleep.switch_off()
    notes():saveSetting("before", { type = G_reader_settings:readSetting(TYPE), picture = G_reader_settings:readSetting(PICTURE), message = G_reader_settings:isTrue(MESSAGE) }):flush()
    G_reader_settings:saveSetting(TYPE, "document_cover"):saveSetting(PICTURE, Sleep.file):makeFalse(MESSAGE):flush()
end

-- Puts back what was there before. Whoever has picked another kind of sleep screen in KOReader since keeps that.
function Sleep.switch_off()
    local on = Sleep.is_on()
    local before = notes():readSetting("before") or on and { message = true }
    if not before then return end
    if on then G_reader_settings:saveSetting(TYPE, before.type or "disable") end
    if G_reader_settings:readSetting(PICTURE) == Sleep.file then
        if before.picture then G_reader_settings:saveSetting(PICTURE, before.picture) else G_reader_settings:delSetting(PICTURE) end
    end
    if before.message then G_reader_settings:makeTrue(MESSAGE) end
    G_reader_settings:flush()
    notes():delSetting("before"):flush()
end

-- Whether the picture shows less than what has been read by now.
function Sleep.is_old(mark) return notes():readSetting("mark") ~= mark or lfs.attributes(Sleep.file, "mode") ~= "file" end

-- From now on the picture has to be drawn again, even if KOReader is closed before that has happened.
function Sleep.outdate() notes():delSetting("day"):flush() end

function Sleep.drawn_today() return notes():readSetting("day") == os.date("%Y-%m-%d") end

return Sleep
