-- Turns KOReader's reading statistics into books, and books into sheets. No database code in here.
local min, max, ceil, floor = math.min, math.max, math.ceil, math.floor

local Logbook = {}

local WORTH_A_MAP = 600 -- seconds: less than this was only a look inside
local AT_THE_END = 0.98 -- share of the book, where KOReader knows the position
local MOST_PAGES = 0.9  -- share of the pages seen, where it does not: some pages are always skipped
local A_START = 3       -- books a new year needs before its sheet comes to the front

-- One space between words, none around a line.
local function tidy(text) return ((text or ""):gsub("[ \t]+", " "):gsub(" ?\n ?", "\n"):gsub("^%s+", ""):gsub("%s+$", "")) end

-- books:  rows { id, title, authors, pages, read_pages, md5 }
-- days:   rows { id, day = "2026-12-31", seconds, last = time of the last page }
-- states: by md5, { status = "complete" | "reading" | "abandoned", percent = 0..1, file }, for files that still exist
function Logbook.books(books, days, states)
    local by_id, by_name, list = {}, {}, {}
    for _, row in ipairs(books) do
        local title, author = tidy(row.title), tidy(row.authors ~= "N/A" and row.authors or "") -- KOReader writes N/A for "no author"
        local name = title .. "\n" .. author
        local book = by_name[name]
        if not book then
            book = { title = title, author = author, on = {}, days = 0, seconds = 0, last = -math.huge, share = 0, entries = {} }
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
        if book.seconds >= WORTH_A_MAP then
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
            book.file = state.file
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

local function sheet(year, books, part, parts)
    local pages, on, days = 0, {}, 0
    for _, b in ipairs(books) do
        pages = pages + floor(b.pages * b.read + 0.5)
        for day in pairs(b.on) do
            if day:sub(1, 4) == year and not on[day] then on[day] = true; days = days + 1 end
        end
    end
    return { year = year, books = books, part = part, parts = parts, pages = pages, days = days }
end

-- One sheet for each year, or several of the same size where a year has more books than fit on one.
function Logbook.sheets(books, most)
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
            sheets[#sheets + 1] = sheet(year, some, part, parts)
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

return Logbook
