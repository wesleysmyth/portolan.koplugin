local T = ...
local ffi = require("ffi")
local Chart = require("portolan/chart")
local Dice = require("portolan/dice")
local Kinds = require("portolan/kinds")
local Stamps = require("portolan/stamps")

local function measure(text, px)
    local n = 0
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + (#c > 2 and 1 or 0.5) end
    return n * px
end

local untidy = { "Dracula", "The Strange Case of Dr Jekyll and Mr Hyde (Annotated Edition) - Robert Louis Stevenson", "20000_Leagues_Under_the_Seas", "Война и мир",
    "吾輩は猫である", "Alice's Adventures in Wonderland & Through the Looking-Glass: The Complete Illustrated Edition", "Emma", "scan_0047_final_v2" }

local function sheet(n, seed)
    local roll, books = Dice.new(seed or 1), {}
    for i = 1, n do
        books[i] = { title = untidy[(i - 1) % #untidy + 1] .. (i > #untidy and " " .. i or ""), author = "Author " .. i % 9, pages = 90 + math.floor(roll() * 800),
            read = 1, days = 1 + math.floor(roll() * 25), status = "complete", current = false }
        if i % 9 == 4 then books[i].status, books[i].read = "abandoned", 0.2 end
        if i % 11 == 6 then books[i].status, books[i].read = "reading", 0.6 end
    end
    books[n].status, books[n].read, books[n].current = "reading", 0.45, true
    return { year = "2026", books = books, part = 1, parts = 1, pages = 5210, days = 121 }
end

local function draw(books, w, h, pause) return Chart.draw{ sheet = books, w = w, h = h, measure = measure, pause = pause } end

-- The same sheet with the route from book to book on it.
local function routed(s) s.route = s.books; return s end

local KINDS = {}
for kind in pairs(Kinds.names) do KINDS[#KINDS + 1] = kind end
table.sort(KINDS)

-- The same sheet with a kind for every book but each seventh.
local function sorted_by_kind(s)
    for i, b in ipairs(s.books) do b.kind = i % 7 ~= 0 and KINDS[(i * 3 + #s.books) % #KINDS + 1] or nil end
    return s
end

local charts = {}
for _, c in ipairs{ { 1, 758, 1024 }, { 3, 758, 1024 }, { 15, 758, 1024 }, { 15, 1264, 1680 }, { 32, 1264, 1680 }, { 15, 1680, 1264 }, { 22, 600, 800 } } do
    for seed = 1, 3 do
        local map = draw(sheet(c[1], seed), c[2], c[3])
        map.name = ("%d books on %dx%d, seed %d"):format(c[1], c[2], c[3], seed)
        charts[#charts + 1] = map
        local with_route = draw(routed(sheet(c[1], seed)), c[2], c[3])
        with_route.name, with_route.plain = map.name .. ", with route", map
        charts[#charts + 1] = with_route
        local with_emblems = draw(sorted_by_kind(sheet(c[1], seed)), c[2], c[3])
        with_emblems.name, with_emblems.bare = map.name .. ", with emblems", map
        charts[#charts + 1] = with_emblems
        if seed == 1 then
            local with_both = draw(sorted_by_kind(routed(sheet(c[1], seed))), c[2], c[3])
            with_both.name, with_both.bare = map.name .. ", with route and emblems", map
            charts[#charts + 1] = with_both
        end
    end
end

local function tone(map, x, y) return map.ink.px[math.floor(y + 0.5) * map.ink.w + math.floor(x + 0.5)] end

T.test("the same books give the same map, point for point", function()
    local a, b = draw(sheet(15), 758, 1024), draw(sheet(15), 758, 1024)
    T.ok(ffi.string(a.ink.px, 758 * 1024) == ffi.string(b.ink.px, 758 * 1024), "the two differ")
end)

T.test("every name stands on clean paper", function()
    for _, map in ipairs(charts) do
        for _, text in ipairs(map.texts) do
            local half = measure(text.text, text.px) / 2
            for y = text.y, text.y + text.px do for x = text.x - half, text.x + half do
                T.ok(tone(map, x, y) == 255, ("%s: ink under %q"):format(map.name, text.text))
            end end
        end
    end
end)

T.test("nothing is drawn on the frame", function()
    for _, map in ipairs(charts) do
        local w, h = map.ink.w, map.ink.h
        local bare = Chart.frame(w, h)
        for y = 0, h - 1 do for x = 0, w - 1 do
            local rim = math.min(x, y, w - 1 - x, h - 1 - y)
            if rim < map.margin * 0.7 then T.ok(map.ink.px[y * w + x] == bare.px[y * w + x], ("%s: at %d, %d"):format(map.name, x, y)) end
        end end
    end
end)

T.test("the ship of the current book lies in the water", function()
    for _, map in ipairs(charts) do
        T.ok(map.ship, map.name .. ": no ship")
        local size = map.ship.size -- the whole ship, from the waves to the top of the masts
        for across = -1.4, 1.4, 0.1 do for up = -1.65, 0.65, 0.1 do
            T.ok(not map.land(map.ship.x + across * size, map.ship.y + up * size), map.name .. ": the ship ran aground")
        end end
    end
end)

T.test("capes that reach out past the landing place don't catch the ship either", function()
    for _, first in ipairs{ 28, 84 } do -- two sheets on which they once did
        local books = {}
        for k = 1, first == 28 and 5 or 3 do books[k] = { title = "Book " .. first + k, author = "A" .. k, pages = 200 + 90 * k, read = 1, days = 5, status = "complete" } end
        books[#books].status, books[#books].read, books[#books].current = "reading", 0.4, true
        local map = Chart.draw{ sheet = { year = "2026", books = books, part = 1, parts = 1, pages = 1, days = 1 }, w = 758, h = 1024,
            measure = function(t, px) return #t * px / 2 end }
        for across = -1.4, 1.4, 0.1 do for up = -1.65, 0.65, 0.1 do
            T.ok(not map.land(map.ship.x + across * map.ship.size, map.ship.y + up * map.ship.size), "aground at Book " .. first + #books)
        end end
    end
end)

T.test("the coast is solid as far as the book was read, and dashed beyond", function()
    for _, map in ipairs(charts) do
        for _, isle in ipairs(map.isles) do
            if isle.shape then
                local gaps, points, loop = { [true] = 0, [false] = 0 }, { [true] = 0, [false] = 0 }, isle.loops[1]
                for i, p in ipairs(loop) do
                    local q = loop[i % #loop + 1]
                    local x, y, dark = (p[1] + q[1]) / 2, (p[2] + q[2]) / 2, false
                    local known = isle.known(x, y)
                    for dy = 0, 1 do for dx = 0, 1 do dark = dark or tone(map, math.floor(x) + dx, math.floor(y) + dy) < (known and 110 or 190) end end
                    points[known], gaps[known] = points[known] + 1, gaps[known] + (dark and 0 or 1)
                end
                local name = ("%s: %s"):format(map.name, isle.book.title)
                T.equal(gaps[true], 0, name .. ": gaps in the known coast")
                if isle.book.status == "complete" then T.equal(points[false], 0, name .. ": unknown coast of a finished book") end
                if points[false] > 40 then
                    local share = gaps[false] / points[false]
                    T.ok(share > 0.15 and share < 0.7, ("%s: %.0f%% gaps in the unknown coast"):format(name, 100 * share))
                end
            end
        end
    end
end)

T.test("twice the pages, twice the land", function()
    local map = draw({ year = "2026", part = 1, parts = 1, pages = 600, days = 9, books = {
        { title = "A", author = "", pages = 200, read = 1, days = 3, status = "complete" },
        { title = "B", author = "", pages = 400, read = 1, days = 3, status = "complete" } } }, 758, 1024)
    T.ok(math.abs(map.isles[2].scale ^ 2 / map.isles[1].scale ^ 2 - 2) < 1e-6, "ratio of the areas")
end)

T.test("one giant book does not shrink the others to dots", function()
    local books = sheet(12)
    books.books[5].pages = 9000
    for _, isle in ipairs(draw(books, 758, 1024).isles) do T.ok(isle.shape == nil or isle.scale > 38, isle.book.title .. " is tiny: " .. isle.scale) end
end)

T.test("no sea creature appears twice", function()
    for _, map in ipairs(charts) do
        local seen = {}
        for _, c in ipairs(map.creatures) do T.ok(not seen[c.name], map.name .. ": two of " .. c.name); seen[c.name] = true end
    end
end)

T.test("no line runs through a sea creature", function()
    local seen = 0
    for _, map in ipairs(charts) do
        for _, c in ipairs(map.creatures) do
            seen = seen + 1
            for x = c.box[1], c.box[3] do for _, y in ipairs{ c.box[2], c.box[4] } do T.equal(tone(map, x, y), 255, map.name .. ": above or below the " .. c.name) end end
            for y = c.box[2], c.box[4] do for _, x in ipairs{ c.box[1], c.box[3] } do T.equal(tone(map, x, y), 255, map.name .. ": beside the " .. c.name) end end
        end
    end
    T.ok(seen > 20, "only " .. seen .. " creatures to look at")
end)

T.test("the sea is drawn along known shores only, so the unread part of a book looks unexplored", function()
    local known, unknown = { 0, 0 }, { 0, 0 }
    for _, map in ipairs(charts) do
        local u = math.sqrt(map.ink.w * map.ink.h / (758 * 1024))
        for _, isle in ipairs(map.isles) do
            if isle.book.status == "reading" then
                local loop = isle.loops[1]
                for i = 1, #loop do
                    local p, q = loop[i], loop[i % #loop + 1]
                    local dx, dy = q[1] - p[1], q[2] - p[2]
                    local d = math.sqrt(dx * dx + dy * dy)
                    local along = isle.shape.along((p[1] - isle.x) / isle.scale, (p[2] - isle.y) / isle.scale)
                    local group = along < isle.book.read - 0.1 and known or along > isle.book.read + 0.1 and unknown
                    local x, y = p[1] + dy / d * 4.6 * u, p[2] - dx / d * 4.6 * u
                    if group and d > 0 then group[1] = group[1] + 1; group[2] = group[2] + (tone(map, x, y) < 200 and 1 or 0) end
                end
            end
        end
    end
    T.ok(known[2] / known[1] > 0.4, ("known shore: %.0f%% with a line"):format(100 * known[2] / known[1]))
    T.ok(unknown[2] / unknown[1] < 0.04, ("unknown shore: %.0f%% with a line"):format(100 * unknown[2] / unknown[1]))
end)

T.test("a tap on an island finds its book, a tap on the title none", function()
    for _, map in ipairs(charts) do
        for _, isle in ipairs(map.isles) do
            T.equal(map.book_at((isle.box[1] + isle.box[3]) / 2, (isle.box[2] + isle.box[4]) / 2), isle.book, map.name)
        end
        T.equal(map.book_at(map.margin + 4, map.margin + 4), nil)
    end
end)

T.test("the work comes in small pieces, so the reader can still turn a page", function()
    local last, worst = os.clock(), 0
    local function pause() local now = os.clock(); worst = math.max(worst, now - last); last = now end
    draw(sheet(32), 1264, 1680, pause)
    draw(sheet(3), 1264, 1680, pause)
    draw(sorted_by_kind(routed(sheet(32))), 1264, 1680, pause)
    pause()
    T.ok(worst < 0.08, ("longest piece %.3f s"):format(worst))
end)

-- Visits every chart with a route, and tells how large its marks are.
local function each_route(visit)
    for _, map in ipairs(charts) do if map.plain then visit(map, math.sqrt(map.ink.w * map.ink.h / (758 * 1024))) end end
end

-- How far a point lies from a box.
local function outside(b, p) return math.sqrt(math.max(0, b[1] - p[1], p[1] - b[3]) ^ 2 + math.max(0, b[2] - p[2], p[2] - b[4]) ^ 2) end

T.test("the route leads from every book to the next", function()
    each_route(function(map)
        local isle_of = {}
        for _, isle in ipairs(map.isles) do isle_of[isle.book] = isle end
        T.equal(#map.route, #map.isles - 1, map.name .. ": legs")
        for i, leg in ipairs(map.route) do
            T.equal(leg.from, map.isles[i].book, map.name .. ": where a leg begins"); T.equal(leg.to, map.isles[i + 1].book, map.name .. ": where it ends")
            T.ok(#leg.dots > 0, ("%s: nothing to see between %s and %s"):format(map.name, leg.from.title, leg.to.title))
        end
    end)
end)

T.test("without a route there is none, and with one everything else stays point for point", function()
    each_route(function(map, u)
        T.equal(map.plain.route, nil, map.name)
        local w, h, touched = map.ink.w, map.ink.h, {}
        for _, leg in ipairs(map.route) do for _, p in ipairs(leg.dots) do
            for y = math.floor(p[2] - 4 * u), math.ceil(p[2] + 4 * u) do for x = math.floor(p[1] - 4 * u), math.ceil(p[1] + 4 * u) do touched[y * w + x] = true end end
        end end
        for i = 0, w * h - 1 do if map.ink.px[i] ~= map.plain.ink.px[i] and not touched[i] then error(("%s: at %d, %d"):format(map.name, i % w, math.floor(i / w))) end end
        T.equal(#map.texts, #map.plain.texts, map.name .. ": names")
        for i, text in ipairs(map.texts) do T.ok(text.x == map.plain.texts[i].x and text.y == map.plain.texts[i].y, map.name .. ": a name has moved") end
    end)
end)

T.test("every dot of the route lies in open water, clear of the ship and the compass, and doesn't touch another", function()
    each_route(function(map, u)
        local all = {}
        for _, leg in ipairs(map.route) do for _, p in ipairs(leg.dots) do
            T.ok(not map.land(p[1], p[2]), map.name .. ": on land")
            T.ok(tone(map, p[1], p[2]) < 90, ("%s: something covers the dot at %d, %d"):format(map.name, p[1], p[2]))
            T.ok((p[1] - map.compass.x) ^ 2 + (p[2] - map.compass.y) ^ 2 > map.compass.r ^ 2, map.name .. ": on the compass")
            local s = map.ship
            T.ok(outside({ s.x - 1.4 * s.size, s.y - 1.65 * s.size, s.x + 1.4 * s.size, s.y + 0.65 * s.size }, p) > 0, map.name .. ": on the ship")
            for _, q in ipairs(all) do T.ok((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 > (4 * u) ^ 2, map.name .. ": two dots run into each other") end
            all[#all + 1] = p
        end end
    end)
end)

T.test("no dot of the route touches the flag or the cross in a book, even where it stands right behind the shore", function()
    local marks, flag, cross = {}, Stamps.flag, Stamps.cross
    function Stamps.flag(ink, x, y, size, v)
        marks[#marks + 1] = { x - 0.7 * v, y - 1.5 * size, x + 0.7 * v, y } -- the pole
        marks[#marks + 1] = { x, y - 1.5 * size, x + size, y - 0.8 * size }
        flag(ink, x, y, size, v)
    end
    function Stamps.cross(ink, x, y, size, v) marks[#marks + 1] = { x - size, y - size, x + size, y + size }; cross(ink, x, y, size, v) end
    local touched, dots = {}, 0
    for seed = 1, 16 do
        local s = routed(sheet(15, seed))
        s.flag_when_done = seed > 8
        for i, book in ipairs(s.books) do if i % 3 ~= 0 then book.status, book.read = "reading", 0.01 * (i % 5) end end
        marks = {}
        for _, leg in ipairs(draw(s, 758, 1024).route) do
            T.ok(#leg.dots > 0, ("seed %d: nothing to see between %s and %s"):format(seed, leg.from.title, leg.to.title))
            for _, p in ipairs(leg.dots) do
                dots = dots + 1
                for _, mark in ipairs(marks) do if outside(mark, p) < 1.15 then touched[#touched + 1] = ("seed %d at %d, %d"):format(seed, p[1], p[2]) break end end
            end
        end
    end
    Stamps.flag, Stamps.cross = flag, cross
    T.ok(#touched == 0, ("%d of %d dots: %s"):format(#touched, dots, table.concat(touched, "; ")))
end)

-- A sheet of books read in the given numbers of days, all finished but every fourth.
local function sheet_of_days(...)
    local s = sheet(select("#", ...))
    for i, book in ipairs(s.books) do
        book.days, book.current, book.status, book.read = (select(i, ...)), false, "complete", 1
        if i % 4 == 0 then book.status, book.read = "reading", 0.6 end
    end
    return s
end

T.test("one tells a week from a day by the body of the tent, not only by its size: a reader couldn't tell them apart at a glance", function()
    local tents, tent = {}, Stamps.tent
    function Stamps.tent(ink, x, y, size, u, body) tents[#tents + 1] = { x = x, y = y, size = size }; tent(ink, x, y, size, u, body) end
    for _, paper in ipairs{ { 600, 800 }, { 758, 1024 }, { 1264, 1680 } } do
        tents = {}
        local map, dark, white = draw(sheet_of_days(16, 9, 5), paper[1], paper[2]), 0, 0
        for _, t in ipairs(tents) do
            local body, large = 0, false -- the brightest point well inside
            for up = 0.2, 0.5, 0.05 do for aside = -0.5, 0.5, 0.05 do body = math.max(body, tone(map, t.x + aside * t.size, t.y - up * t.size)) end end
            for _, week in ipairs(map.weeks) do large = large or week.x == t.x and week.y == t.y and week.size == t.size end
            if large then dark = dark + (body < 110 and 1 or 0) else white = white + (body > 180 and 1 or 0) end
        end
        local name = paper[1] .. "x" .. paper[2]
        T.equal(#map.weeks, 3, name .. ": weeks"); T.equal(dark, 3, name .. ": dark tents")
        T.equal(#tents, 3 + 2 + 2 + 5, name .. ": tents"); T.equal(white, 9, name .. ": white tents")
    end
    Stamps.tent = tent
end)

T.test("a reader can have the flag for finished books: then the two signs change places, and nothing else moves", function()
    local flag, cross, signs = Stamps.flag, Stamps.cross, {}
    function Stamps.flag(ink, x, y, size, v) signs[#signs + 1] = { "flag", x, y, 1.5 * size + 2 * v }; flag(ink, x, y, size, v) end
    function Stamps.cross(ink, x, y, size, v) signs[#signs + 1] = { "cross", x, y, size + 3 * v }; cross(ink, x, y, size, v) end
    local function signs_of(s)
        signs = {}
        local map, names = draw(s, 1264, 1680), {}
        for i, sign in ipairs(signs) do names[i] = sign[1] end
        return map, table.concat(names, " "), signs
    end
    local s = sheet_of_days(3, 9, 5, 2, 1, 8, 20, 4)
    local before, usual, at = signs_of(s)
    s.flag_when_done = true
    local after, swapped, now = signs_of(s)
    Stamps.flag, Stamps.cross = flag, cross
    T.equal(usual, "cross cross cross flag cross cross cross flag")
    T.equal(swapped, "flag flag flag cross flag flag flag cross")
    local near = {}
    for i, sign in ipairs(now) do
        T.ok(sign[2] == at[i][2] and sign[3] == at[i][3], "a sign has moved")
        local reach = math.ceil(math.max(sign[4], at[i][4]))
        for y = math.floor(sign[3]) - reach, math.ceil(sign[3]) + reach do for x = math.floor(sign[2]) - reach, math.ceil(sign[2]) + reach do near[y * 1264 + x] = true end end
    end
    for i = 0, 1264 * 1680 - 1 do if before.ink.px[i] ~= after.ink.px[i] and not near[i] then error(("at %d, %d"):format(i % 1264, math.floor(i / 1264))) end end
end)

-- Visits every chart with emblems, and tells how large its marks are.
local function each_with_emblems(visit)
    for _, map in ipairs(charts) do if map.bare then visit(map, math.sqrt(map.ink.w * map.ink.h / (758 * 1024))) end end
end

local function apart(a, b, by) return a[3] + by <= b[1] or b[3] + by <= a[1] or a[4] + by <= b[2] or b[4] + by <= a[2] end

T.test("nearly every book whose kind is known gets its emblem, and no other book", function()
    local wanted, found = 0, 0
    each_with_emblems(function(map)
        local seen = {}
        for _, e in ipairs(map.emblems) do
            T.ok(e.book.kind and not seen[e.book], map.name .. ": nobody asked for the emblem of " .. e.book.title)
            seen[e.book], found = true, found + 1
        end
        for _, isle in ipairs(map.isles) do if isle.book.kind then wanted = wanted + 1 end end
        T.equal(#map.bare.emblems, 0, map.name .. ": emblems without a kind")
    end)
    T.ok(found / wanted > 0.95, ("only %d of %d"):format(found, wanted))
end)

T.test("an emblem lies in open water and touches nothing that is written or drawn", function()
    each_with_emblems(function(map, u)
        local others = {}
        for _, t in ipairs(map.texts) do
            local half = measure(t.text, t.px) / 2
            others[#others + 1] = { t.x - half, t.y, t.x + half, t.y + t.px }
        end
        local s, c = map.ship, map.compass
        others[#others + 1] = { s.x - 1.4 * s.size, s.y - 1.65 * s.size, s.x + 1.4 * s.size, s.y + 0.65 * s.size }
        others[#others + 1] = { c.x - c.r, c.y - c.r, c.x + c.r, c.y + c.r }
        for _, creature in ipairs(map.creatures) do others[#others + 1] = creature.box end
        for _, isle in ipairs(map.isles) do if not isle.shape then others[#others + 1] = { isle.x - 12 * u, isle.y - 12 * u, isle.x + 12 * u, isle.y + 8 * u } end end
        for _, leg in ipairs(map.route or {}) do for _, p in ipairs(leg.dots) do others[#others + 1] = { p[1] - u, p[2] - u, p[1] + u, p[2] + u } end end
        for _, e in ipairs(map.emblems) do
            local b, name = e.box, ("%s: the emblem of %s"):format(map.name, e.book.title)
            for y = b[2] - 1, b[4] + 1 do for x = b[1] - 1, b[3] + 1 do T.ok(not map.land(x, y), name .. " on land") end end
            for _, o in ipairs(others) do T.ok(apart(b, o, 0), name .. " touches something") end
            local function clear(x, y) T.ok(tone(map, x, y) > 250, ("%s: a line at %.1f, %.1f, right beside its box from %.1f, %.1f to %.1f, %.1f"):format(name, x, y, unpack(b))) end
            for x = b[1], b[3] do clear(x, b[2] - 1); clear(x, b[4] + 1) end
            for y = b[2], b[4] do clear(b[1] - 1, y); clear(b[3] + 1, y) end
            others[#others + 1] = b
        end
    end)
end)

T.test("one sees which book an emblem belongs to: it lies much closer to that name than to any other", function()
    each_with_emblems(function(map)
        for _, e in ipairs(map.emblems) do
            local middle, own, other = { (e.box[1] + e.box[3]) / 2, (e.box[2] + e.box[4]) / 2 }, 1e9, 1e9
            for _, isle in ipairs(map.isles) do
                if isle.book == e.book then own = outside(isle.name, middle) else other = math.min(other, outside(isle.name, middle)) end
            end
            T.ok(own * 1.5 < other, ("%s: %s, %.0f from its own name and %.0f from another"):format(map.name, e.book.title, own, other))
            T.ok(own < 2.2 * e.size, ("%s: %s, %.0f away from its name"):format(map.name, e.book.title, own))
        end
    end)
end)

T.test("emblems move nothing: around them everything stays point for point", function()
    each_with_emblems(function(map, u)
        if map.route then return end -- which sails around them
        local w, h, touched, room = map.ink.w, map.ink.h, {}, 11 * u -- the lines of the sea end before them, and always with a whole piece
        for _, e in ipairs(map.emblems) do
            for y = math.floor(e.box[2] - room), math.ceil(e.box[4] + room) do for x = math.floor(e.box[1] - room), math.ceil(e.box[3] + room) do touched[y * w + x] = true end end
        end
        for i = 0, w * h - 1 do if map.ink.px[i] ~= map.bare.ink.px[i] and not touched[i] then error(("%s: at %d, %d"):format(map.name, i % w, math.floor(i / w))) end end
        for i, text in ipairs(map.texts) do T.ok(text.x == map.bare.texts[i].x and text.y == map.bare.texts[i].y, map.name .. ": a name has moved") end
    end)
end)

T.test("a tap on an emblem finds its book, wherever it lies", function()
    each_with_emblems(function(map)
        for _, e in ipairs(map.emblems) do T.equal(map.book_at((e.box[1] + e.box[3]) / 2, (e.box[2] + e.box[4]) / 2), e.book, map.name) end
    end)
end)

-- Whether the compass lies on the way from one island to another.
local function compass_between(map, a, b)
    local dx, dy, cx, cy = b.x - a.x, b.y - a.y, map.compass.x - a.x, map.compass.y - a.y
    local t = math.max(0, math.min(1, (cx * dx + cy * dy) / (dx * dx + dy * dy)))
    return math.sqrt((cx - t * dx) ^ 2 + (cy - t * dy) ^ 2) < map.compass.r
end

T.test("where an author's books lie together, the compass doesn't part them", function()
    local parted = { [true] = 0, [false] = 0 }
    for _, together in ipairs{ false, true } do
        for _, n in ipairs{ 5, 8, 15, 22 } do for run = 2, 4 do -- so many books by each author, one after the other
            local s = sheet(n, run)
            for i, b in ipairs(s.books) do b.author = "Author " .. math.floor((i - 1) / run) end
            s.authors_together = together
            local map = draw(s, 1264, 1680)
            for i = 2, n do
                local a, b = map.isles[i - 1], map.isles[i]
                if a.book.author == b.book.author and compass_between(map, a, b) then parted[together] = parted[together] + 1 end
            end
        end end
    end
    T.ok(parted[false] >= 3, "it does so otherwise, or this test sees nothing: " .. parted[false])
    T.equal(parted[true], 0, "authors parted")
end)

T.test("books that name no author don't push the compass away", function()
    local s = sheet(15)
    for _, b in ipairs(s.books) do b.author = "" end
    local before = draw(s, 758, 1024)
    s.authors_together = true
    T.ok(ffi.string(before.ink.px, 758 * 1024) == ffi.string(draw(s, 758, 1024).ink.px, 758 * 1024), "the two differ")
end)

T.test("small screens get fewer books on a sheet, because letters can't shrink with them", function()
    T.equal(Chart.most_books(1264, 1680), 32)
    T.equal(Chart.most_books(758, 1024), 32)
    local small = Chart.most_books(600, 800)
    T.ok(small >= 15 and small <= 30, "600x800 holds " .. small)
    for _, map in ipairs(charts) do for _, text in ipairs(map.texts) do T.ok(text.px >= 13, "letters of " .. text.px) end end
end)

T.test("wherever the layout can't fit the names, they shrink before anything breaks", function()
    for _, paper in ipairs{ { 600, 800 }, { 800, 480 }, { 480, 800 }, { 1024, 758 } } do
        local most = Chart.most_books(paper[1], paper[2])
        local map = draw(sheet(most), paper[1], paper[2])
        T.equal(#map.isles, most, paper[1] .. "x" .. paper[2])
    end
end)

T.test("the imprint of a saved picture breaks the lower frame from step to step, and touches nothing else", function()
    for _, paper in ipairs{ { 600, 800 }, { 758, 1024 }, { 1072, 1448 }, { 1264, 1680 }, { 1680, 1264 }, { 1860, 2480 } } do
        local w, h = paper[1], paper[2]
        local name, bare, mark = w .. "x" .. h, Chart.frame(w, h), Chart.imprint(w, h, "somebody.example.com/portolan.koplugin", measure)
        local x1, y1, x2, y2 = unpack(mark.gap)
        local function clean(y) for x = x1, x2 do if bare.px[y * w + x] ~= 255 then return false end end return true end
        T.equal(x1 + x2, w - 1, name .. ": middle of the gap, twice")
        T.ok(clean(y1 - 1) and clean(y2 + 1), name .. ": a piece of the frame is left above or below the gap")

        local borders, middle = {}, math.floor((y1 + y2) / 2) * w
        for x = 1, w - 1 do borders[x] = bare.px[middle + x] ~= bare.px[middle + x - 1] end
        T.ok((borders[x1 - 1] or borders[x1] or borders[x1 + 1]) and (borders[x2] or borders[x2 + 1] or borders[x2 + 2]), name .. ": the gap ends in the middle of a step")

        local white, lines = x1, 0
        repeat white = white + 1 until bare.px[middle + white] == 255
        for y = y1, y2 do if bare.px[y * w + white] == 0 and bare.px[(y - 1) * w + white] == 255 then lines = lines + 1 end end
        T.equal(lines, 2, name .. ": lines in the gap, the thick one is not to be broken")

        local text = mark.text
        local half = measure(text.text, text.px) / 2
        T.ok(text.x - half > x1 + 3 and text.x + half < x2 - 3, name .. ": the letters touch the ends of the gap")
        for y = text.y, text.y + math.ceil(text.px * 1.1) do -- from the top of an l to the foot of a p
            T.ok(y < h and (y >= y1 and y <= y2 or clean(y)), name .. ": the letters touch the thick line or leave the paper")
        end
        T.ok(text.px >= 11, name .. ": letters of " .. text.px)
    end
end)
