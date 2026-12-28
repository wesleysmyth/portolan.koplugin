-- Reads KOReader's own reading statistics. Only reads: nothing is ever written to them.
local BookInfo = require("apps/filemanager/filemanagerbookinfo")
local DataStorage = require("datastorage")
local DocSettings = require("docsettings")
local ReadHistory = require("readhistory")
local SQ3 = require("lua-ljsqlite3/init")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local _ = require("gettext")

local Source = {}

local function database() return DataStorage:getSettingsDir() .. "/statistics.sqlite3" end

local function with_database(use)
    if lfs.attributes(database(), "mode") ~= "file" then return end
    local ok, result = pcall(function()
        local conn = SQ3.open(database(), "ro")
        local good, value = pcall(use, conn)
        conn:close()
        if not good then error(value, 0) end
        return value
    end)
    if ok then return result end
    logger.warn("Portolan: can't read the reading statistics:", result)
    error(_("KOReader's reading statistics can't be read."), 0)
end

-- Runs a query and calls row(...) for each line of its answer.
local function each(conn, query, row)
    local columns, count = conn:exec(query)
    if not columns then return end
    for i = 1, count do
        local values = {}
        for k = 1, #columns do
            local v = columns[k][i]
            values[k] = type(v) == "cdata" and tonumber(v) or v
        end
        row(unpack(values, 1, #columns))
    end
end

-- What KOReader knows about the books whose files are still there: finished, on hold, how far. By the fingerprint the statistics use.
local function states(ui, pause, with_keywords)
    local found = {}
    for _, item in ipairs(ReadHistory.hist) do
        if not item.dim and DocSettings:hasSidecarFile(item.file) then
            local open = ui.document and ui.document.file == item.file
            local settings = open and ui.doc_settings or DocSettings:open(item.file)
            local reader = open and (ui.rolling or ui.paging)
            local mark = settings:readSetting("partial_md5_checksum")
            if mark and not found[mark] then
                local summary = settings:readSetting("summary")
                found[mark] = { file = item.file, status = summary and summary.status, percent = reader and reader:getLastPercent() or settings:readSetting("percent_finished"),
                    keywords = with_keywords and BookInfo.extendProps(settings:readSetting("doc_props"), item.file).keywords or nil } -- the reader's own, if they have changed them in KOReader
            end
            pause()
        end
    end
    return found
end

-- The three tables that the logbook wants.
function Source.read(ui, pause, with_keywords)
    if ui.statistics and ui.document then ui.statistics:insertDB() end -- what was read since the book was opened
    local books, days = {}, {}
    with_database(function(conn)
        each(conn, "SELECT id, title, authors, pages, total_read_pages, md5, series FROM book", function(id, title, authors, pages, read_pages, md5, series)
            books[#books + 1] = { id = id, title = title, authors = authors, pages = pages, read_pages = read_pages, md5 = md5 or "", series = series }
        end)
        pause()
        each(conn, [[SELECT id_book, strftime('%Y-%m-%d', start_time, 'unixepoch', 'localtime') AS day, SUM(duration), MAX(start_time)
            FROM page_stat_data GROUP BY id_book, day]], function(id, day, seconds, last)
            days[#days + 1] = { id = id, day = day, seconds = seconds, last = last }
        end)
    end)
    pause()
    return books, days, states(ui, pause, with_keywords)
end

-- Changes whenever something new was read.
function Source.mark()
    return with_database(function(conn)
        local mark
        each(conn, "SELECT COUNT(*), MAX(start_time) FROM page_stat_data", function(count, last) mark = ("%s-%s"):format(count, last) end)
        return mark
    end) or "none"
end

return Source
