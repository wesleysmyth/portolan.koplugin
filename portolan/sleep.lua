-- The chart as KOReader's sleep screen. KOReader can show any picture file there, so nothing has to be patched:
-- the picture is drawn ahead of time and KOReader's own setting points to it.
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local lfs = require("libs/libkoreader-lfs")

local Sleep = {}

local TYPE, PICTURE = "screensaver_type", "screensaver_document_cover"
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
function Sleep.save(picture, mark)
    lfs.mkdir(folder)
    local fresh = folder .. "/new.png"
    os.remove(fresh)
    picture:writePNG(fresh) -- says nothing about success, so look at the file
    if (lfs.attributes(fresh, "size") or 0) == 0 or not os.rename(fresh, Sleep.file) then return false end
    notes():saveSetting("mark", mark):saveSetting("day", os.date("%Y-%m-%d")):flush()
    return true
end

function Sleep.switch_on()
    if Sleep.is_on() then return end
    notes():saveSetting("before", { type = G_reader_settings:readSetting(TYPE), picture = G_reader_settings:readSetting(PICTURE) }):flush()
    G_reader_settings:saveSetting(TYPE, "document_cover"):saveSetting(PICTURE, Sleep.file):flush()
end

function Sleep.switch_off()
    if not Sleep.is_on() then return end
    local before = notes():readSetting("before") or {}
    G_reader_settings:saveSetting(TYPE, before.type or "disable")
    if before.picture then G_reader_settings:saveSetting(PICTURE, before.picture) else G_reader_settings:delSetting(PICTURE) end
    G_reader_settings:flush()
end

-- Whether the picture shows less than what has been read by now.
function Sleep.is_old(mark) return notes():readSetting("mark") ~= mark or lfs.attributes(Sleep.file, "mode") ~= "file" end

function Sleep.drawn_today() return notes():readSetting("day") == os.date("%Y-%m-%d") end

return Sleep
