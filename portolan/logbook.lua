-- Turns KOReader's reading statistics into books, and books into sheets. No database code in here.
local Kinds = require("portolan/kinds")
local min, max, ceil, floor = math.min, math.max, math.ceil, math.floor

local Logbook = {}

local WORTH_A_MAP = 600 -- seconds: less than this was only a look inside
local AT_THE_END = 0.98 -- share of the book, where KOReader knows the position
local MOST_PAGES = 0.9  -- share of the pages seen, where it does not: some pages are always skipped
local A_START = 3       -- books a new year needs before its sheet comes to the front

-- One space between words, none around a line.
local function tidy(text) return ((text or ""):gsub("[ \t]+", " "):gsub(" ?\n ?", "\n"):gsub("^%s+", ""):gsub("%s+$", "")) end

-- KOReader writes "Name #3", "Name", or N/A for "no series".
local function series_name(text)
    local name = tidy(((text or "N/A"):gsub(" #[%d.]+$", "")))
    return name ~= "N/A" and name ~= "" and name or nil
end

-- books:  rows { id, title, authors, pages, read_pages, md5, series }
-- days:   rows { id, day = "2026-12-31", seconds, last = time of the last page }
-- states: by md5, { status = "complete" | "reading" | "abandoned", percent = 0..1, file, keywords }, for files that still exist
-- Keywords are only there if somebody wants to see the kinds of the books.
-- off:    { [name] = true } for books that stay off the chart. By name, because a file that is written anew gets another fingerprint.
function Logbook.books(books, days, states, off)
    local by_id, by_name, list = {}, {}, {}
    for _, row in ipairs(books) do
        local title, author = tidy(row.title), tidy(row.authors ~= "N/A" and row.authors or "") -- KOReader writes N/A for "no author"
        local name = title .. "\n" .. author
        local book = by_name[name]
        if not book then
            book = { name = name, title = title, author = author, on = {}, days = 0, seconds = 0, last = -math.huge, share = 0, entries = {} }
            by_name[name], list[#list + 1] = book, book
        end
        book.entries[row.id] = { row = row, last = 0 }
        by_id[row.id] = book
    end
    for _, d in ipairs(days) do
        local book = by_id[d.id]
        if book and d.day then -- a damaged time has no day
            if not book.on[d.day] then book.on[d.day] = true; book.days = book.days + 1 end
            book.seconds = book.seconds + d.seconds
            book.entries[d.id].last = max(book.entries[d.id].last, d.last)
            if d.last >= book.last then book.last, book.last_day = d.last, d.day end
            if not book.first_day or d.day < book.first_day then book.first_day = d.day end
        end
    end
    local kept = {}
    for _, book in ipairs(list) do
        if book.seconds >= WORTH_A_MAP and not (off and off[book.name]) then
            local newest, state
            for _, e in pairs(book.entries) do
                local row = e.row
                if not newest or e.last > newest.last then newest = e end
                if (row.pages or 0) > 0 then book.share = max(book.share, min(1, (row.read_pages or 0) / row.pages)) end
            end
            state = states[newest.row.md5]
            if not state then for _, e in pairs(book.entries) do state = state or states[e.row.md5] end end
            state = state or {}
            book.pages = max(1, newest.row.pages or 1)
            book.series = series_name(newest.row.series)
            for _, e in pairs(book.entries) do book.series = book.series or series_name(e.row.series) end
            book.file = state.file
            local keywords = state.keywords
            for _, e in pairs(book.entries) do keywords = keywords or states[e.row.md5] and states[e.row.md5].keywords end
            book.kind = Kinds.of(keywords)
            book.read = min(1, max(0, state.percent or book.share))
            if state.status == "complete" or book.read >= (state.percent and AT_THE_END or MOST_PAGES) and state.status ~= "abandoned" then
                book.status, book.read = "complete", 1
            else
                book.status = state.status == "abandoned" and "abandoned" or "reading"
            end
            book.entries, book.share, book.current = nil, nil, false
            kept[#kept + 1] = book
        end
    end
    table.sort(kept, function(a, b)
        if a.last ~= b.last then return a.last < b.last end
        return a.title < b.title
    end)
    local latest = kept[#kept]
    if latest then latest.current = latest.status == "reading" end
    return kept
end

-- For each book the place of the newest one of its kind.
local function newest_of(books, kind)
    local last = {}
    for i, b in ipairs(books) do last[kind(b)] = i end
    return function(b) return last[kind(b)] end
end

-- The same books with each author's together, and among those the ones of a series. Every group lies where its newest book was, so the book read last stays the last.
local function by_author(books)
    local author = newest_of(books, function(b) return b.author ~= "" and b.author or b end)
    local series = newest_of(books, function(b) return b.series and b.author .. "\n" .. b.series or b end) -- publishers have series, too, with many authors
    local own = newest_of(books, function(b) return b end)
    local order = { unpack(books) }
    table.sort(order, function(a, b)
        if author(a) ~= author(b) then return author(a) < author(b) end
        if series(a) ~= series(b) then return series(a) < series(b) end
        return own(a) < own(b)
    end)
    return order
end

local function sheet(year, books, part, parts, authors_together)
    local pages, on, days = 0, {}, 0
    for _, b in ipairs(books) do
        pages = pages + floor(b.pages * b.read + 0.5)
        for day in pairs(b.on) do
            if day:sub(1, 4) == year and not on[day] then on[day] = true; days = days + 1 end
        end
    end
    return { year = year, books = books, part = part, parts = parts, pages = pages, days = days, authors_together = authors_together }
end

-- One sheet for each year, or several of the same size where a year has more books than fit on one.
-- On a sheet the books lie in the order of reading, or by author if one wants that. The route, for those who want it, always goes by the reading.
function Logbook.sheets(books, most, authors_together, with_route, flag_when_done)
    local years, by_year = {}, {}
    for _, b in ipairs(books) do
        local year = b.last_day:sub(1, 4)
        if not by_year[year] then by_year[year] = {}; years[#years + 1] = year end
        table.insert(by_year[year], b)
    end
    local sheets = {}
    for _, year in ipairs(years) do
        local all = by_year[year]
        local parts = ceil(#all / most)
        for part = 1, parts do
            local some = {}
            for i = floor(#all * (part - 1) / parts) + 1, floor(#all * part / parts) do some[#some + 1] = all[i] end
            sheets[#sheets + 1] = sheet(year, authors_together and by_author(some) or some, part, parts, authors_together)
            sheets[#sheets].route, sheets[#sheets].flag_when_done = with_route and some or nil, flag_when_done
        end
    end
    return sheets
end

-- The number of the sheet to show first.
function Logbook.front(sheets)
    local n = #sheets
    if n > 1 and sheets[n].parts == 1 and #sheets[n].books < A_START then return n - 1 end
    return n
end

-- The number of the sheet to go on with when a book has left another one: the same again, or the one before if that was its only book.
function Logbook.instead(sheets, old)
    local at = 1
    for i, s in ipairs(sheets) do
        if s.year < old.year or s.year == old.year and s.part <= old.part then at = i end
    end
    return at
end

return Logbook
