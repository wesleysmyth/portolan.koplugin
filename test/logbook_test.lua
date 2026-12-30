local T = ...
local Logbook = require("portolan/logbook")

-- A small library: one table for the books, one for the days they were read on, as the statistics give them.
local function library()
    local lib = { books = {}, days = {}, states = {} }
    function lib.add(title, author, more)
        more = more or {}
        local id = #lib.books + 1
        lib.books[id] = { id = id, title = title, authors = author, pages = more.pages or 300, read_pages = more.read_pages or 300, md5 = more.md5 or "md5-" .. id, series = more.series }
        for _, day in ipairs(more.days or { "2026-03-01" }) do
            lib.days[#lib.days + 1] = { id = id, day = day, seconds = more.seconds or 3600, last = tonumber((day:gsub("-", ""))) * 100 + id }
        end
        lib.states[lib.books[id].md5] = more.state
        return id
    end
    function lib.read(off) return Logbook.books(lib.books, lib.days, lib.states, off) end
    return lib
end

T.test("a book looked into for less than ten minutes is not a book read", function()
    local lib = library()
    lib.add("KOReader Quickstart Guide", nil, { seconds = 400 })
    lib.add("Emma", "Jane Austen", { seconds = 700 })
    local books = lib.read()
    T.equal(#books, 1); T.equal(books[1].title, "Emma")
end)

T.test("books come in the order in which they were last read", function()
    local lib = library()
    lib.add("Second", nil, { days = { "2026-01-05", "2026-02-10" } })
    lib.add("First", nil, { days = { "2026-02-01" } })
    lib.add("Third", nil, { days = { "2026-02-11" } })
    local names = {}
    for i, b in ipairs(lib.read()) do names[i] = b.title end
    T.equal(table.concat(names, " "), "First Second Third")
end)

T.test("a book whose file was replaced has two entries but is one island", function()
    local lib = library()
    lib.add("Emma", "Jane Austen", { days = { "2026-01-01", "2026-01-02" }, pages = 400, read_pages = 200, md5 = "old" })
    lib.add("Emma", "Jane Austen", { days = { "2026-01-02", "2026-01-03" }, pages = 480, read_pages = 470, md5 = "new", state = { status = "complete" } })
    local books = lib.read()
    T.equal(#books, 1)
    T.equal(books[1].days, 3, "days, the shared one counted once")
    T.equal(books[1].seconds, 4 * 3600, "time")
    T.equal(books[1].pages, 480, "pages of the newer file")
    T.equal(books[1].status, "complete")
end)

T.test("KOReader's own status decides", function()
    local lib = library()
    lib.add("Done", nil, { read_pages = 10, state = { status = "complete", percent = 0.5 } })
    lib.add("On hold", nil, { read_pages = 290, state = { status = "abandoned", percent = 0.9 } })
    lib.add("Going on", nil, { read_pages = 290, state = { status = "reading", percent = 0.4 } })
    local books = lib.read()
    T.equal(books[1].status, "complete"); T.equal(books[1].read, 1)
    T.equal(books[2].status, "abandoned")
    T.equal(books[3].status, "reading"); T.equal(books[3].read, 0.4)
end)

T.test("a book at its last page counts as finished even if nobody ticked it off", function()
    local lib = library()
    lib.add("Read", nil, { state = { status = "reading", percent = 0.99 } })
    T.equal(lib.read()[1].status, "complete")
end)

T.test("for a deleted book the pages read decide", function()
    local lib = library()
    lib.add("Finished and deleted", nil, { pages = 300, read_pages = 280 })
    lib.add("Dropped and deleted", nil, { pages = 300, read_pages = 60 })
    local books = lib.read()
    T.equal(books[1].status, "complete")
    T.equal(books[2].status, "reading"); T.equal(books[2].read, 0.2)
end)

T.test("only the book read last carries the ship, and only while it is unfinished", function()
    local lib = library()
    lib.add("Left lying", nil, { days = { "2026-01-01" }, read_pages = 30 })
    lib.add("Now", nil, { days = { "2026-02-01" }, read_pages = 30 })
    local books = lib.read()
    T.equal(books[1].current, false); T.equal(books[2].current, true)
    lib.add("Later", nil, { days = { "2026-02-02" }, read_pages = 300 })
    for _, b in ipairs(lib.read()) do T.equal(b.current, false, b.title) end
end)

T.test("broken numbers in old statistics do not break the map", function()
    local lib = library()
    lib.add("No pages", nil, { pages = 0, read_pages = 0 })
    lib.add("More than all", nil, { pages = 100, read_pages = 900 })
    lib.add(nil, nil, {})
    lib.days[#lib.days + 1] = { id = 99, day = "2026-01-01", seconds = 9999, last = 1 } -- its book is gone
    local books = lib.read()
    T.equal(#books, 3)
    for _, b in ipairs(books) do T.ok(b.pages >= 1 and b.read >= 0 and b.read <= 1 and b.title ~= nil, "sound numbers") end
end)

T.test("each year has its own sheet, and a book lies in the year it was last read", function()
    local lib = library()
    for i = 1, 4 do lib.add("Old " .. i, nil, { days = { "2025-05-0" .. i } }) end
    lib.add("Across", nil, { days = { "2025-12-30", "2026-01-02" }, pages = 500 })
    for i = 1, 3 do lib.add("New " .. i, nil, { days = { "2026-05-0" .. i }, pages = 100, read_pages = 100 }) end
    local sheets = Logbook.sheets(lib.read(), 40)
    T.equal(#sheets, 2)
    T.equal(sheets[1].year, "2025"); T.equal(#sheets[1].books, 4)
    T.equal(sheets[2].year, "2026"); T.equal(#sheets[2].books, 4)
    T.equal(sheets[2].pages, 600, "pages really read: 300 of 500, and three times 100")
    T.equal(sheets[2].days, 4, "days of that year only")
end)

T.test("a full year goes on several even sheets instead of one unreadable one", function()
    local lib = library()
    for i = 1, 90 do lib.add("Book " .. i, nil, { days = { ("2026-%02d-%02d"):format(1 + math.floor(i / 28), 1 + i % 28) } }) end
    local sheets = Logbook.sheets(lib.read(), 40)
    T.equal(#sheets, 3)
    for i, s in ipairs(sheets) do
        T.equal(#s.books, 30); T.equal(s.part, i); T.equal(s.parts, 3)
    end
    T.equal(sheets[1].books[1].title, "Book 1"); T.equal(sheets[3].books[30].title, "Book 90")
end)

T.test("in January last year's sheet stays up until the new one has three books", function()
    local lib = library()
    for i = 1, 5 do lib.add("Old " .. i, nil, { days = { "2026-05-0" .. i } }) end
    lib.add("New 1", nil, { days = { "2027-01-02" } }); lib.add("New 2", nil, { days = { "2027-01-09" } })
    T.equal(Logbook.front(Logbook.sheets(lib.read(), 40)), 1)
    lib.add("New 3", nil, { days = { "2027-01-20" } })
    T.equal(Logbook.front(Logbook.sheets(lib.read(), 40)), 2)
end)

T.test("someone with a single book sees that book", function()
    local lib = library()
    lib.add("Only", nil, {})
    T.equal(Logbook.front(Logbook.sheets(lib.read(), 40)), 1)
    T.equal(#Logbook.sheets({}, 40), 0)
end)

T.test("spaces in a name are no reason for another island: FB2 files give 'Jane  Austen'", function()
    local rows = { { id = 1, title = "Emma", authors = "Jane Austen", pages = 400, read_pages = 400, md5 = "a" },
        { id = 2, title = " Emma ", authors = "Jane  Austen", pages = 410, read_pages = 5, md5 = "b" } }
    local days = { { id = 1, day = "2026-01-02", seconds = 4000, last = 100 }, { id = 2, day = "2026-01-03", seconds = 700, last = 200 } }
    local books = Logbook.books(rows, days, {})
    T.equal(#books, 1); T.equal(books[1].author, "Jane Austen"); T.equal(books[1].title, "Emma")
end)

T.test("several authors stay on lines of their own", function()
    local books = Logbook.books({ { id = 1, title = "Good Omens", authors = "Terry  Pratchett\nNeil Gaiman", pages = 400, read_pages = 400, md5 = "a" } },
        { { id = 1, day = "2026-01-02", seconds = 4000, last = 100 } }, {})
    T.equal(books[1].author, "Terry Pratchett\nNeil Gaiman")
end)

T.test("the sample chart is one full year that shows every kind of book", function()
    local Sample = require("portolan/sample")
    local sheets = Logbook.sheets(Logbook.books(Sample.tables(2026)), 32)
    T.equal(#sheets, 1); T.equal(sheets[1].year, "2026")
    local kinds = {}
    for _, b in ipairs(sheets[1].books) do kinds[b.status] = true end
    T.ok(kinds.complete and kinds.abandoned and kinds.reading, "all three kinds")
    T.ok(sheets[1].books[#sheets[1].books].current, "the last one is being read")
end)

T.test("KOReader writes N/A where a book names no author: that is no author, or all such books would share a landscape", function()
    local lib = library()
    lib.add("A scanned thing", "N/A")
    T.equal(lib.read()[1].author, "")
end)

T.test("a time that no calendar knows doesn't cost the other books their chart", function()
    local lib = library()
    local id = lib.add("Emma", "Jane Austen")
    lib.days[#lib.days + 1] = { id = id, day = nil, seconds = 60, last = 99999999999999 }
    local book = lib.read()[1]
    T.equal(book.days, 1); T.equal(book.last_day, "2026-03-01")
end)

T.test("a clock that once stood before 1970 doesn't cost anybody the chart", function()
    local lib = library()
    lib.add("Emma", "Jane Austen", { days = {} })
    lib.days[1] = { id = 1, day = "1969-12-31", seconds = 3600, last = -5000 }
    lib.add("Kim", "Rudyard Kipling")
    T.equal(#Logbook.sheets(lib.read(), 32), 2)
end)

-- The titles on the only sheet of a year, one book read each day.
local function in_order(rows, by_author)
    local lib = library()
    for i, r in ipairs(rows) do lib.add(r[1], r[2], { series = r[3], days = { ("2026-01-%02d"):format(i) } }) end
    local names = {}
    for i, b in ipairs(Logbook.sheets(lib.read(), 40, by_author)[1].books) do names[i] = b.title end
    return table.concat(names, ", ")
end

T.test("an author's books lie together if one wants that, and only then", function()
    local rows = { { "Dune", "Herbert" }, { "Emma", "Austen" }, { "Kim", "Kipling" }, { "Persuasion", "Austen" }, { "Ulysses", "Joyce" } }
    T.equal(in_order(rows, false), "Dune, Emma, Kim, Persuasion, Ulysses", "in the order of reading")
    T.equal(in_order(rows, true), "Dune, Kim, Emma, Persuasion, Ulysses", "by author")
end)

T.test("the voyage still ends at the book read last, with its author's other books before it", function()
    T.equal(in_order({ { "Emma", "Austen" }, { "Dune", "Herbert" }, { "Kim", "Kipling" }, { "Persuasion", "Austen" } }, true), "Dune, Kim, Emma, Persuasion")
end)

T.test("among an author's books those of one series lie side by side", function()
    T.equal(in_order({ { "The Final Empire", "Sanderson", "Mistborn #1" }, { "The Way of Kings", "Sanderson", "Stormlight #1" }, { "Elantris", "Sanderson", "N/A" },
        { "The Well of Ascension", "Sanderson", "Mistborn #2.5" }, { "Warbreaker", "Sanderson", "N/A" } }, true),
        "The Way of Kings, Elantris, The Final Empire, The Well of Ascension, Warbreaker")
end)

T.test("a book keeps its series when its newer file names none", function()
    local lib = library()
    lib.add("The Final Empire", "Sanderson", { md5 = "old", series = "Mistborn #1", days = { "2026-01-01" } })
    lib.add("The Final Empire", "Sanderson", { md5 = "new", series = "N/A", days = { "2026-01-02" } })
    T.equal(lib.read()[1].series, "Mistborn")
end)

T.test("a publisher's series doesn't tear authors apart", function()
    T.equal(in_order({ { "Emma", "Austen", "Penguin Classics #1" }, { "Kim", "Kipling", "Penguin Classics #2" }, { "Persuasion", "Austen", "N/A" }, { "Dracula", "Stoker", "Penguin Classics #3" } }, true),
        "Kim, Emma, Persuasion, Dracula")
end)

T.test("books that name no author have nothing in common", function()
    T.equal(in_order({ { "scan_1", "N/A" }, { "Emma", "Austen" }, { "scan_2", "N/A" }, { "Kim", "Kipling" } }, true), "scan_1, Emma, scan_2, Kim")
end)

T.test("lying by author changes places only: every sheet keeps its books, pages and days", function()
    local lib = library()
    for i = 1, 90 do lib.add("Book " .. i, "Author " .. i % 7, { days = { ("2026-%02d-%02d"):format(1 + math.floor(i / 28), 1 + i % 28) }, read_pages = 100 + i }) end
    local function read(by_author)
        local text = {}
        for i, s in ipairs(Logbook.sheets(lib.read(), 40, by_author)) do
            local names = {}
            for k, b in ipairs(s.books) do names[k] = b.title end
            table.sort(names)
            text[i] = ("%s %d/%d %d %d: %s"):format(s.year, s.part, s.parts, s.pages, s.days, table.concat(names, ", "))
        end
        return table.concat(text, "\n")
    end
    T.equal(read(true), read(false))
end)

T.test("the sheet says how its books lie, because the compass has to make way for an author's", function()
    local lib = library()
    lib.add("Emma", "Austen")
    T.equal(Logbook.sheets(lib.read(), 40, true)[1].authors_together, true)
    T.ok(not Logbook.sheets(lib.read(), 40)[1].authors_together, "in the order of reading")
end)

T.test("the route goes from book to book as they were read, wherever their islands lie, and only if one wants it", function()
    local lib = library()
    for i, row in ipairs{ { "Dune", "Herbert" }, { "Emma", "Austen" }, { "Kim", "Kipling" }, { "Persuasion", "Austen" } } do lib.add(row[1], row[2], { days = { "2026-03-0" .. i } }) end
    for _, by_author in ipairs{ false, true } do
        local sheet, names = Logbook.sheets(lib.read(), 40, by_author, true)[1], {}
        for i, b in ipairs(sheet.route) do names[i] = b.title end
        T.equal(table.concat(names, ", "), "Dune, Emma, Kim, Persuasion", by_author and "by author" or "in the order of reading")
    end
    T.equal(Logbook.sheets(lib.read(), 40, true)[1].route, nil, "nobody asked for it")
end)

T.test("a year on two sheets has a route on each, with the books of that sheet", function()
    local lib = library()
    for i = 1, 7 do lib.add("Book " .. i, "A" .. i % 2, { days = { "2026-03-0" .. i } }) end
    for _, sheet in ipairs(Logbook.sheets(lib.read(), 4, true, true)) do
        local here = {}
        for _, b in ipairs(sheet.books) do here[b] = true end
        T.equal(#sheet.route, #sheet.books, "sheet " .. sheet.part)
        for _, b in ipairs(sheet.route) do T.ok(here[b], b.title .. " lies on another sheet") end
    end
end)

T.test("a sheet knows when its reader wants the flag for finished books", function()
    local lib = library()
    lib.add("Emma", "Austen")
    T.equal(Logbook.sheets(lib.read(), 40, false, false, true)[1].flag_when_done, true)
    T.ok(not Logbook.sheets(lib.read(), 40, true, true)[1].flag_when_done, "nobody asked for it")
end)

T.test("the kind of a book comes from its keywords, and a book without them is still a book", function()
    local lib = library()
    lib.add("The King of Elfland's Daughter", "Lord Dunsany", { state = { status = "complete", keywords = "Fantasy fiction\nFairies -- Fiction" } })
    lib.add("Ulysses", "James Joyce", { state = { status = "complete", keywords = "Psychological fiction" } })
    lib.add("Emma", "Jane Austen", { state = { status = "complete" } })
    lib.add("Deleted long ago", nil)
    local kinds = {}
    for i, b in ipairs(lib.read()) do kinds[i] = tostring(b.kind) end
    T.equal(table.concat(kinds, " "), "magic nil nil nil")
end)

T.test("a book whose file was replaced keeps the kind that is known from either file", function()
    local lib = library()
    lib.add("Emma", "Jane Austen", { days = { "2026-01-01" }, md5 = "old", state = { keywords = "Love stories" } })
    lib.add("Emma", "Jane Austen", { days = { "2026-01-02" }, md5 = "new", state = { status = "complete" } })
    local books = lib.read()
    T.equal(#books, 1); T.equal(books[1].status, "complete"); T.equal(books[1].kind, "love")
end)

T.test("the sample has the keywords that a library gives to its books, but only for those who ask", function()
    local Sample = require("portolan/sample")
    local function kinds(...)
        local list = {}
        for _, b in ipairs(Logbook.books(Sample.tables(...))) do list[#list + 1] = b.kind end
        return table.concat(list, " ")
    end
    T.equal(kinds(2026), "")
    T.equal(kinds(2026, true), "horror space love adventure horror space love crime love crime history adventure") -- not the three novels without a fitting keyword
end)

local function titles(books)
    local names = {}
    for i, b in ipairs(books) do names[i] = b.title end
    return table.concat(names, " ")
end

T.test("a book taken off the chart stays away when its file is written anew, as exported notes are after each reading", function()
    local lib = library()
    lib.add("Emma", "Jane Austen")
    lib.add("Jane Austen - Emma", nil, { md5 = "notes in March" })
    local off = { [lib.read()[2].name] = true }
    T.equal(titles(lib.read(off)), "Emma")
    lib.add(" Jane  Austen - Emma ", "N/A", { md5 = "notes in April", days = { "2026-04-01" } })
    T.equal(titles(lib.read(off)), "Emma")
    T.equal(titles(lib.read()), "Emma Jane Austen - Emma", "and comes back whole")
end)

T.test("another author's book of the same title stays on the chart", function()
    local lib = library()
    lib.add("Poems", "Emily Dickinson")
    lib.add("Poems", "John Keats")
    local left = lib.read({ [lib.read()[1].name] = true })
    T.equal(#left, 1); T.equal(left[1].author, "John Keats")
end)

T.test("the ship sails to the book read last among those on the chart", function()
    local lib = library()
    lib.add("Emma", "Jane Austen", { days = { "2026-03-01" }, state = { status = "reading", percent = 0.4 } })
    lib.add("Notes", nil, { days = { "2026-03-02" }, state = { status = "reading", percent = 0.4 } })
    local books = lib.read()
    T.ok(books[2].current and not books[1].current)
    T.ok(lib.read({ [books[2].name] = true })[1].current, "Emma has the ship")
end)

T.test("when a book leaves its sheet, the same sheet comes back, or the one before if there is none any more", function()
    local function at(old, ...) return Logbook.instead({ ... }, old) end
    local y24, y25, y26 = { year = "2024", part = 1 }, { year = "2025", part = 1 }, { year = "2026", part = 1 }
    local second, third = { year = "2025", part = 2 }, { year = "2025", part = 3 }
    T.equal(at(y25, y24, y25, y26), 2, "the year is still there")
    T.equal(at(second, y24, y25, second, third, y26), 3, "so is its second part")
    T.equal(at(third, y24, y25, second, y26), 3, "the last part is gone")
    T.equal(at(y25, y24, y26), 1, "the year is gone")
    T.equal(at(y26, y24, y25), 2, "the last year is gone")
    T.equal(at(y24, y25, y26), 1, "the first year is gone")
end)
