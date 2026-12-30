-- Draws the test sheets with the plugin's own code and writes the bare points, for same.mjs.
-- usage, from the plugin's folder: luajit dump.lua OUTFOLDER
package.path = "./?.lua;" .. package.path
local ffi = require("ffi")
local Chart, Dice, Isle, Title = require("portolan/chart"), require("portolan/dice"), require("portolan/isle"), require("portolan/title")
local Logbook, Sample, Kinds = require("portolan/logbook"), require("portolan/sample"), require("portolan/kinds")
local out = arg[1]

local function measure(text, px)
    local n = 0
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + (#c > 2 and 1 or 0.5) end
    return n * px
end

local untidy = { "Dracula", "The Strange Case of Dr Jekyll and Mr Hyde (Annotated Edition) - Robert Louis Stevenson", "20000_Leagues_Under_the_Seas", "Война и мир",
    "吾輩は猫である", "Alice's Adventures in Wonderland & Through the Looking-Glass: The Complete Illustrated Edition", "Emma", "scan_0047_final_v2" }
local function sheet(n, seed)
    local roll, books = Dice.new(seed), {}
    for i = 1, n do
        books[i] = { title = untidy[(i - 1) % #untidy + 1] .. (i > #untidy and " " .. i or ""), author = "Author " .. i % 9, pages = 90 + math.floor(roll() * 800),
            read = 1, days = 1 + math.floor(roll() * 25), status = "complete", current = false }
        if i % 9 == 4 then books[i].status, books[i].read = "abandoned", 0.2 end
        if i % 11 == 6 then books[i].status, books[i].read = "reading", 0.6 end
    end
    books[n].status, books[n].read, books[n].current = "reading", 0.45, true
    return { year = "2026", books = books, part = 1, parts = 1, pages = 5210, days = 121 }
end

local function quote(text) return '"' .. text:gsub('[\\"]', "\\%0"):gsub("%c", function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
local function json(v)
    if type(v) == "table" then
        local parts = {}
        if #v > 0 or next(v) == nil then for _, x in ipairs(v) do parts[#parts + 1] = json(x) end return "[" .. table.concat(parts, ",") .. "]" end
        for k, x in pairs(v) do if k ~= "on" then parts[#parts + 1] = quote(k) .. ":" .. json(x) end end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    if type(v) == "number" then return ("%.17g"):format(v) end
    return type(v) == "string" and quote(v) or tostring(v)
end

local index = {}
local function keep(name, s, w, h)
    local map = Chart.draw{ sheet = s, w = w, h = h, measure = measure }
    local f = assert(io.open(out .. "/" .. name .. ".grey", "wb"))
    f:write(ffi.string(map.ink.px, w * h)); f:close()
    local plain, place, dots, emblems = {}, {}, {}, {}
    for k, v in pairs(s) do plain[k] = v end
    for i, b in ipairs(s.books) do place[b] = i - 1 end
    for i, e in ipairs(map.emblems) do emblems[i] = { book = place[e.book], x = e.x, y = e.y, size = e.size, box = e.box } end
    if s.route then -- the same books again, so their places in the list are enough
        plain.route = {}
        for i, b in ipairs(s.route) do plain.route[i] = place[b] end
        for i, leg in ipairs(map.route) do dots[i] = leg.dots end
    end
    index[#index + 1] = { name = name, w = w, h = h, sheet = plain, texts = map.texts, dots = dots, emblems = emblems, weeks = map.weeks }
end
for i, c in ipairs{ { 1, 758, 1024 }, { 3, 758, 1024 }, { 15, 758, 1024 }, { 15, 1264, 1680 }, { 32, 1264, 1680 }, { 15, 1680, 1264 }, { 22, 600, 800 }, { 9, 1080, 2160 } } do
    keep(("b%d-%dx%d"):format(c[1], c[2], c[3]), sheet(c[1], i), c[2], c[3])
end
local fours = sheet(15, 9) -- four books by each author, and the compass has to wait for one of them
for i, b in ipairs(fours.books) do b.author = "Author " .. math.floor((i - 1) / 4) end
fours.authors_together = true
keep("by-author", fours, 1264, 1680)
keep("sample-by-author", Logbook.sheets(Logbook.books(Sample.tables(2026)), 32, true)[1], 1264, 1680)
keep("sample", Logbook.sheets(Logbook.books(Sample.tables(2026)), 32)[1], 1264, 1680)
for i, c in ipairs{ { 1, 758, 1024 }, { 2, 758, 1024 }, { 15, 1264, 1680 }, { 22, 600, 800 }, { 32, 1264, 1680 }, { 15, 1680, 1264 } } do
    local s = sheet(c[1], 20 + i)
    s.route = s.books
    keep(("route-b%d-%dx%d"):format(c[1], c[2], c[3]), s, c[2], c[3])
end
for _, seed in ipairs{ 1, 2, 5 } do -- many books barely begun, whose flags stand right behind the shore
    local s = sheet(15, seed)
    for i, b in ipairs(s.books) do if i % 3 ~= 0 then b.status, b.read = "reading", 0.01 * (i % 5) end end
    s.route = s.books
    keep("route-begun-" .. seed, s, 758, 1024)
end
keep("route-sample", Logbook.sheets(Logbook.books(Sample.tables(2026)), 32, false, true)[1], 1264, 1680)
keep("route-sample-by-author", Logbook.sheets(Logbook.books(Sample.tables(2026)), 32, true, true)[1], 758, 1024)

for i, c in ipairs{ { 15, 758, 1024 }, { 32, 1264, 1680, "route" } } do -- the flag for finished books
    local s = sheet(c[1], 60 + i)
    s.flag_when_done, s.route = true, c[4] and s.books
    keep(("flags-b%d-%dx%d"):format(c[1], c[2], c[3]), s, c[2], c[3])
end

local names = {}
for kind in pairs(Kinds.names) do names[#names + 1] = kind end
table.sort(names)
for i, c in ipairs{ { 1, 758, 1024 }, { 3, 758, 1024 }, { 9, 1080, 2160 }, { 15, 1680, 1264 }, { 22, 600, 800 }, { 32, 1264, 1680 }, { 15, 1264, 1680, "route" }, { 32, 758, 1024, "route" } } do
    local s = sheet(c[1], 40 + i)
    for k, b in ipairs(s.books) do if k % 7 ~= 3 then b.kind = names[(k + 3 * i) % #names + 1] end end -- some books have none
    s.route = c[4] and s.books
    keep(("kinds-%sb%d-%dx%d"):format(c[4] and "route-" or "", c[1], c[2], c[3]), s, c[2], c[3])
end
keep("kinds-sample", Logbook.sheets(Logbook.books(Sample.tables(2026, true)), 32)[1], 1264, 1680)
keep("kinds-sample-small", Logbook.sheets(Logbook.books(Sample.tables(2026, true)), 32, true, true)[1], 600, 800)

local bit = require("bit")
local function coast(shape)
    local text = { shape.land }
    for _, p in ipairs(shape.coast) do text[#text + 1] = ("%.2f %.2f"):format(p[1], p[2]) end
    return bit.tohex(Dice.hash(table.concat(text, " ")))
end
local islands, titles = {}, {}
for i = 1, 1000 do
    local title, author = untidy[(i - 1) % #untidy + 1] .. " " .. i, i % 5 == 0 and "" or "Author " .. i % 60
    local isle = Isle.of(title, author)
    islands[i] = { title, author, coast(isle), Isle.mark(isle) }
end
for _, t in ipairs{ "Dune (Dune, #1)", "A - B", "Frank Herbert - Dune", "Dune - Frank Herbert", "  [x] ", "a_b__c", "The Lord of the Rings: The Fellowship of the Ring", "{{}} (((", "One; Two; Three four five six",
    "Harry Potter und der Orden des Phönix (Harry Potter, #5)", "Pneumonoultramicroscopicsilicovolcanoconiosis", "—dash— here", "", "Ends with colon:", "Les Misérables – Victor Hugo", untidy[2], untidy[5] .. untidy[5], untidy[6] } do
    for _, room in ipairs{ 60, 128, 175 } do
        titles[#titles + 1] = { t, "Frank Herbert", room, Title.fit(t, "Frank Herbert", function(x) return measure(x, 16) end, room) }
    end
end
-- Whatever the plugin's own test asks about kinds, so that its new lines are compared without anybody copying them.
local keywords, of = {}, Kinds.of
function Kinds.of(k)
    keywords[#keywords + 1] = { keywords = k, kind = of(k) }
    return keywords[#keywords].kind
end
local silent = function() end
assert(loadfile("test/kinds_test.lua"))({ test = function(_, body) body() end, ok = silent, equal = silent })
for _, k in ipairs{ "ÄRGER UM DIE KRIMIS", "Œuvres de GUERRE", "ŒUVRES", "Spy\194\160novel", "War×peace", "Straße\nMÄRCHEN", "ЖАНР\nHorror", "war’s end",
    "Ángel, Émile, 1840-1902 -- Travel", "Ørsted, Hans, 1777-1851 -- Physics", "Kinder\r\nLiebe", "Þjóð, ævi, saga", "crime, ÉTÉ, war, Ýmir" } do Kinds.of(k) end
Kinds.of = of

local f = assert(io.open(out .. "/index.json", "wb"))
f:write(json{ charts = index, islands = islands, titles = titles, keywords = keywords }); f:close()
