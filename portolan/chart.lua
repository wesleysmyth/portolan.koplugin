-- Draws one sheet of books as a sea chart. Plain LuaJIT: no KOReader code, so it can be tested alone.
local ffi = require("ffi")
local Contour = require("portolan/contour")
local Dice = require("portolan/dice")
local Emblems = require("portolan/emblems")
local Ink = require("portolan/ink")
local Isle = require("portolan/isle")
local Layout = require("portolan/layout")
local Stamps = require("portolan/stamps")
local Title = require("portolan/title")
local Voyage = require("portolan/voyage")
local floor, ceil, max, min, sqrt, abs, sin, cos, pi =
    math.floor, math.ceil, math.max, math.min, math.sqrt, math.abs, math.sin, math.cos, math.pi

local Chart = {}

local FULL_SHEET = 32       -- books: with more, the names get too small to read on paper of this size
local SMALLEST_LETTERS = 13 -- points on the screen

-- All sizes grow with the paper: 1 on a screen of 758 x 1024.
local function unit(w, h) return sqrt(w * h / (758 * 1024)) end

local function letters(n, u) return max(SMALLEST_LETTERS, floor((n <= 8 and 17.5 or n <= 16 and 16 or n <= 24 and 14.5 or 13.4) * u + 0.5)) end

-- How many books one sheet of this size can hold.
function Chart.most_books(w, h)
    local shrink = min(1, 13.4 * unit(w, h) / SMALLEST_LETTERS)
    return max(1, floor(FULL_SHEET * shrink * shrink))
end

-- The frame's measures from the edge of the paper inwards: two lines, a and b, with black and white steps between them, and a thick line, c.
local function rim(w, h)
    local m, u = floor(min(w, h) * 0.055), unit(w, h)
    local a, b, c = floor(m * 0.3), floor(m * 0.52), floor(m * 0.68)
    local function steps(long) return 2 * floor((long - 2 * b) / (52 * u) / 2 + 0.5) + 1 end -- an odd number, so all corners look alike
    local function thick(line) return max(1, floor(line * u + 0.5)) end
    return { margin = m, a = a, b = b, c = c, across = steps(w), down = steps(h), thick = { a = thick(1.3), b = thick(1.1), c = thick(2.2) } }
end

-- Paper with the frame of a chart.
function Chart.frame(w, h)
    local ink, r = Ink.new(w, h), rim(w, h)
    local a, b = r.a, r.b
    for k = 0, r.across - 1, 2 do
        local x1, x2 = b + (w - 1 - 2 * b) * k / r.across, b + (w - 1 - 2 * b) * (k + 1) / r.across
        ink:bar(x1, a, x2, b); ink:bar(x1, h - 1 - b, x2, h - 1 - a)
    end
    for k = 0, r.down - 1, 2 do
        local y1, y2 = b + (h - 1 - 2 * b) * k / r.down, b + (h - 1 - 2 * b) * (k + 1) / r.down
        ink:bar(a, y1, b, y2); ink:bar(w - 1 - b, y1, w - 1 - a, y2)
    end
    for line, thick in pairs(r.thick) do
        local d, t = r[line], thick - 1
        ink:bar(d, d, w - 1 - d, d + t); ink:bar(d, h - 1 - d - t, w - 1 - d, h - 1 - d)
        ink:bar(d, d, d + t, h - 1 - d); ink:bar(w - 1 - d - t, d, w - 1 - d, h - 1 - d)
    end
    return ink, r.margin
end

-- Where a saved picture names its source, like the printer on an old map: in the middle of the lower frame, which is broken there from step to step.
-- Returns the gap (its first and last points), how thick the lines are that close it at both ends, and the text.
function Chart.imprint(w, h, text, measure)
    local r = rim(w, h)
    local px, step = floor(r.c / 2), (w - 1 - 2 * r.b) / r.across
    local steps = 2 * ceil(((measure(text, px, "name") + 1.5 * px) / step - 1) / 2) + 1 -- odd, because there is a step in the middle
    local x1 = floor((w - 1 - steps * step) / 2 + 0.5)
    return {
        gap = { x1, h - r.b - r.thick.b, w - 1 - x1, h - 1 - r.a }, thick = r.thick.a,
        text = { text = text, x = (w - 1) / 2, y = floor(h - 1 - (r.a + r.b) / 2 - 0.54 * px + 0.5), px = px, style = "name" },
    }
end

local function thousands(n)
    local text = tostring(floor(n))
    repeat local before = text; text = text:gsub("^(%d+)(%d%d%d)", "%1,%2") until text == before
    return text
end

local function plural(n, one, many) return thousands(n) .. " " .. (n == 1 and one or many) end

-- The title in its plate, at the top left. Returns its box and its lines.
local function plan_title(sheet, x, y, u, measure)
    local small, large = max(SMALLEST_LETTERS, floor(12.5 * u + 0.5)), floor(38 * u + 0.5)
    local count = plural(#sheet.books, "book", "books") .. " · " .. plural(sheet.pages, "page", "pages") .. " · " .. plural(sheet.days, "day", "days")
    local lines = { { text = "A chart of the books read in", px = small, style = "name" }, { text = sheet.year, px = large, style = "title" }, { text = count, px = small, style = "name" } }
    if sheet.parts > 1 then lines[4] = { text = ("Sheet %d of %d"):format(sheet.part, sheet.parts), px = small, style = "name" } end
    local wide = 0
    for _, l in ipairs(lines) do wide = max(wide, measure(l.text, l.px, l.style)) end
    local pad = 13 * u
    local at = y + pad
    for _, l in ipairs(lines) do
        l.x, l.y = floor(x + pad + wide / 2 + 0.5), floor(at + 0.5)
        at = at + l.px * (l.style == "title" and 1.12 or 1.34)
    end
    return { x, y, x + wide + 2 * pad, at + pad - small * 0.3 }, lines
end

local function each_loop(shape, visit)
    visit(shape.coast)
    for _, l in ipairs(shape.islets) do visit(l) end
    for _, l in ipairs(shape.lakes) do visit(l) end
end

-- What a book needs on the paper: land or wreck, its name, and for the current book room for a ship at the landing place.
local function plan_book(book, weight, look, measure)
    local u, px = look.u, look.px
    local lines = Title.fit(book.title, book.author, function(t) return measure(t, px, "name") end, look.name_room)
    local wide = 0
    for _, l in ipairs(lines) do wide = max(wide, measure(l, px, "name")) end
    local item = { book = book, lines = lines, name_w = wide, name_h = #lines * px * 1.18 }
    item.shape = book.status ~= "abandoned" and Isle.of(book.title, book.author) or nil
    -- Everything relative to the middle of the island, for a given scale.
    function item.plan(scale)
        local s = item.shape
        local plan = { scale = scale * weight }
        local x1, y1, x2, y2, name_y
        if s then
            local k = plan.scale
            local middle = (s.box[1] + s.box[3]) / 2 * k
            x1, y1, x2, y2 = s.box[1] * k, s.box[2] * k, s.box[3] * k, s.box[4] * k
            local low = -math.huge
            each_loop(s, function(loop) for _, p in ipairs(loop) do
                if abs(p[1] * k - middle) < wide / 2 + 4 * u then low = max(low, p[2] * k) end
            end end)
            plan.name_x, name_y = middle, low + 5.5 * u
        else
            x1, y1, x2, y2 = -1.7 * look.wreck, -1.6 * look.wreck, 1.7 * look.wreck, 0.95 * look.wreck
            plan.name_x, name_y = 0, y2 + 3 * u
        end
        plan.name_y = name_y
        x1, x2 = min(x1, plan.name_x - wide / 2), max(x2, plan.name_x + wide / 2)
        y2 = max(y2, name_y + item.name_h)
        if book.current and s then
            local lx, ly = s.at(0)
            local away, aground = look.ship * 1.6 + 5 * u, nil
            repeat -- capes may reach further out than the landing place
                away, aground = away + 4 * u, false
                plan.ship_x, plan.ship_y = lx * plan.scale - s.heading[1] * away, ly * plan.scale - s.heading[2] * away
                each_loop(s, function(loop) for _, p in ipairs(loop) do
                    local x, y = (p[1] * plan.scale - plan.ship_x) / look.ship, (p[2] * plan.scale - plan.ship_y) / look.ship
                    aground = aground or x > -1.75 and x < 1.75 and y > -2 and y < 1
                end end)
            until not aground
            x1, x2 = min(x1, plan.ship_x - look.ship * 1.6), max(x2, plan.ship_x + look.ship * 1.6)
            y1, y2 = min(y1, plan.ship_y - look.ship * 1.7), max(y2, plan.ship_y + look.ship * 1.1)
        end
        plan.x1, plan.y1, plan.x2, plan.y2 = x1 - look.gap, y1 - look.gap, x2 + look.gap, y2 + look.gap * 0.6
        return plan
    end
    function item.box(scale)
        local p = item.plan(scale)
        return p.x2 - p.x1, p.y2 - p.y1
    end
    return item
end

-- The compass comes a little after the middle of the voyage. Where an author's books lie together it waits until they are past.
local function compass_place(sheet)
    local books, at = sheet.books, #sheet.books - floor(#sheet.books * 0.4) + 1
    while sheet.authors_together and books[at] and books[at].author ~= "" and books[at].author == books[at - 1].author do at = at + 1 end
    return at
end

-- Places all books and the compass. If the names leave no room, they get less and less of it.
local function plan_sheet(sheet, w, h, margin, u, measure, pause)
    local n = #sheet.books
    local inner = margin * 0.8
    local area = { inner, inner, w - 1 - inner, h - 1 - inner }
    local plate, lines = plan_title(sheet, inner + 5 * u, inner + 5 * u, u, measure)
    local sizes = {}
    for i, b in ipairs(sheet.books) do sizes[i] = b.pages end
    table.sort(sizes)
    local usual = sizes[floor((n + 1) / 2)]
    for _, tight in ipairs{ 1, 0.8, 0.6, 0.45, 0.3 } do
        local look = { u = u, px = letters(n, u), ship = (n <= 4 and 17 or 12.5) * u, wreck = (n <= 4 and 24 or n <= 24 and 17 or 14) * u, creature = (n <= 4 and 34 or 24) * u,
            name_room = (n <= 12 and 175 or 128) * u * tight, gap = (n <= 12 and 9 or 5.5) * u * tight }
        local items = {}
        for i, b in ipairs(sheet.books) do
            local pages = max(usual / 3.2, min(usual * 3.2, b.pages))
            items[i] = plan_book(b, sqrt(pages / usual), look, measure)
            pause()
        end
        local r = (n <= 4 and 70 or n <= 8 and 60 or n <= 24 and 50 or 40) * u * (0.6 + 0.4 * tight)
        table.insert(items, compass_place(sheet), { compass = r, box = function() return r * 2 + 16 * u, r * 2.2 + 16 * u end })
        local scale, places = Layout.pack(items, area, { { area[1], area[2], plate[3] + 8 * u, plate[4] + 8 * u } }, pause)
        if scale then return items, scale, places, plate, lines, look end
    end
    error("Portolan: this sheet is too small for its books")
end

-- Rounds the corners of a line until its points lie close enough together.
local function smooth(loop, spacing)
    for _ = 1, 3 do
        local long = 0
        for i = 1, #loop do
            local p, q = loop[i], loop[i % #loop + 1]
            long = long + sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2)
        end
        if long / #loop <= spacing then break end
        local finer = {}
        for i = 1, #loop do
            local p, q = loop[i], loop[i % #loop + 1]
            finer[#finer + 1] = { p[1] * 0.75 + q[1] * 0.25, p[2] * 0.75 + q[2] * 0.25 }
            finer[#finer + 1] = { p[1] * 0.25 + q[1] * 0.75, p[2] * 0.25 + q[2] * 0.75 }
        end
        loop = finer
    end
    return loop
end

-- A coarse grid over the paper that knows for every place whose land it is, how far away the nearest shore lies,
-- and whether that shore has been read about.
local function survey(isles, names, w, h, margin, u, pause)
    local step = max(2, floor(3.2 * u + 0.5))
    local gw, gh = ceil(w / step) + 2, ceil(h / step) + 2
    local size = gw * gh
    local owner, quiet = ffi.new("int16_t[?]", size), ffi.new("uint8_t[?]", size)
    local far, sx, sy = ffi.new("double[?]", size), ffi.new("float[?]", size), ffi.new("float[?]", size)
    local known = ffi.new("uint8_t[?]", size)
    for i = 0, size - 1 do far[i] = 1e9 end
    for n, isle in ipairs(isles) do
        if isle.loops then
            local loops, low, high = {}, math.huge, -math.huge
            for i, loop in ipairs(isle.loops) do
                loops[i] = {}
                for k, p in ipairs(loop) do
                    local x, y = p[1] / step, p[2] / step
                    local seen = isle.known(p[1], p[2]) and 1 or 0
                    loops[i][k] = { x, y }
                    low, high = min(low, y), max(high, y)
                    for iy = floor(y), floor(y) + 1 do for ix = floor(x), floor(x) + 1 do
                        local at, dx, dy = iy * gw + ix, ix * step - p[1], iy * step - p[2]
                        local d = sqrt(dx * dx + dy * dy)
                        if d < far[at] then far[at], sx[at], sy[at], known[at] = d, p[1], p[2], seen end
                    end end
                end
            end
            Contour.rows(loops, floor(low), ceil(high), function(y, a, b) for x = a, b do owner[y * gw + x] = n end end)
            pause()
        end
    end
    -- No line of the sea may be drawn in this box.
    local function hush(box)
        for y = max(0, floor(box[2] / step)), min(gh - 1, ceil(box[4] / step)) do
            for x = max(0, floor(box[1] / step)), min(gw - 1, ceil(box[3] / step)) do quiet[y * gw + x] = 1 end
        end
    end
    local rim = margin * 0.75
    hush{ 0, 0, w, rim }; hush{ 0, h - rim, w, h }; hush{ 0, 0, rim, h }; hush{ w - rim, 0, w, h }
    for _, box in ipairs(names) do hush(box) end
    -- Each place takes over the nearest shore of its neighbours, once from the top and once from the bottom.
    local function sweep(from, to, by, neighbours)
        for y = from, to, by do
            for x = by > 0 and 1 or gw - 2, by > 0 and gw - 2 or 1, by do
                local i = y * gw + x
                for k = 1, 4 do
                    local j = i + neighbours[k]
                    if far[j] < 1e9 then
                        local dx, dy = x * step - sx[j], y * step - sy[j]
                        local d = sqrt(dx * dx + dy * dy)
                        if d < far[i] then far[i], sx[i], sy[i], known[i] = d, sx[j], sy[j], known[j] end
                    end
                end
            end
            if y % 64 == 0 then pause() end
        end
    end
    sweep(1, gh - 1, 1, { -1, -gw, -gw - 1, -gw + 1 })
    sweep(gh - 2, 0, -1, { 1, gw, gw + 1, gw - 1 })
    local map = { step = step, gw = gw, gh = gh, owner = owner, far = far, quiet = quiet, known = known, hush = hush }
    local function index(x, y)
        local ix, iy = floor(x / step + 0.5), floor(y / step + 0.5)
        if ix < 0 or iy < 0 or ix >= gw or iy >= gh then return end
        return iy * gw + ix
    end
    function map.owner_at(x, y) local i = index(x, y); return i and owner[i] or 0 end
    function map.far_at(x, y) local i = index(x, y); return i and far[i] or 0 end
    function map.quiet_at(x, y) local i = index(x, y); return not i or quiet[i] == 1 end
    return map
end

-- Thin lines from the compass across the open sea, as on the charts of the 14th century.
local function draw_winds(ink, map, compass, margin, u)
    local step, edge = 4 * u, margin * 0.8
    for k = 0, 31 do
        local dx, dy = sin(k * pi / 16), -cos(k * pi / 16)
        local d = compass.r * 1.12
        while true do
            local x, y = compass.x + dx * d, compass.y + dy * d
            if x < edge or y < edge or x > ink.w - 1 - edge or y > ink.h - 1 - edge then break end
            local x2, y2 = x + dx * step, y + dy * step
            if map.owner_at(x, y) == 0 and map.far_at(x, y) > 26 * u and not map.quiet_at(x, y) and not map.quiet_at(x2, y2) then
                ink:line(x, y, x2, y2, (k % 4 == 0 and 1.0 or 0.7) * u, k % 4 == 0 and 165 or 195)
            end
            d = d + step
        end
    end
end

-- Lines in the water along every shore, paler and more broken the further out they are.
local function draw_ripples(ink, map, u, roll, pause)
    local gw, gh, far, owner, quiet, known, step = map.gw, map.gh, map.far, map.owner, map.quiet, map.known, map.step
    local breaks = Dice.noise(roll)
    local level = ffi.new("double[?]", gw * gh)
    for k, ring in ipairs{ { 4.6, 70, 1.0, 0.16 }, { 9.4, 110, 0.9, 0.32 }, { 15.2, 145, 0.8, 0.42 }, { 22, 180, 0.8, 0.5 } } do
        for i = 0, gw * gh - 1 do level[i] = ring[1] * u - far[i] end
        local function draw(ax, ay, bx, by)
            local x, y = ax * step, ay * step
            if breaks(x / (30 * u) + k * 7, y / (12 * u)) > ring[4] then
                ink:line(x, y, bx * step, by * step, ring[3] * u, ring[2])
            end
        end
        for y = 1, gh - 3 do
            for x = 1, gw - 3 do
                local i = y * gw + x
                local a = level[i]
                if (a > 0) ~= (level[i + 1] > 0) or (a > 0) ~= (level[i + gw] > 0) or (a > 0) ~= (level[i + gw + 1] > 0) then
                    if known[i] == 1 and owner[i] == 0 and owner[i + 1] == 0 and owner[i + gw] == 0 and owner[i + gw + 1] == 0
                        and quiet[i] + quiet[i + 1] + quiet[i + gw] + quiet[i + gw + 1] == 0 then
                        Contour.cell(level, gw, x, y, draw)
                    end
                end
            end
            if y % 32 == 0 then pause() end
        end
    end
end

local DASH, STEP = 5.4, 10 -- a dash, and from one dash to the next

-- The pen presses harder where the shore faces away from the light. Land not yet read about has a dashed coast.
local function draw_coast(ink, isle, u)
    for n, loop in ipairs(isle.loops) do
        local lake = n > #isle.loops - #isle.shape.lakes
        local walked = 0
        for i = 1, #loop do
            local p, q = loop[i], loop[i % #loop + 1]
            local dx, dy = q[1] - p[1], q[2] - p[2]
            local long = sqrt(dx * dx + dy * dy)
            if long > 0 then
                if isle.known((p[1] + q[1]) / 2, (p[2] + q[2]) / 2) then
                    local shade = (dy - dx) / long * 0.7 -- the outward side, seen from the light at the top left
                    ink:line(p[1], p[2], q[1], q[2], (lake and 1.1 or 1.5 + 1.0 * max(0, shade)) * u)
                else
                    local phase = walked % (STEP * u)
                    for _, dash in ipairs{ { 0, DASH * u - phase }, { STEP * u - phase, long } } do
                        local a, b = dash[1] / long, min(dash[2], long) / long
                        if b > a then ink:line(p[1] + dx * a, p[2] + dy * a, p[1] + dx * b, p[2] + dy * b, 1.1 * u, 90) end
                    end
                end
            end
            walked = walked + long
        end
    end
end

-- Mountains, woods or whatever this author's land looks like, as far as the book was read.
local function draw_land(ink, map, isle, n, u, pause)
    local s, book, scale = isle.shape, isle.book, isle.scale
    local roll = Dice.new(s.seed + 1)
    local relief = Dice.noise(roll)
    local size = max(8 * u, min(20 * u, scale * 0.19))
    local route = {}
    for k = 0, 30 do local x, y = s.at(k / 30); route[k + 1] = { isle.x + x * scale, isle.y + y * scale } end
    local kinds, spots = Stamps.landscapes[s.land], {}
    local wide, tall = (s.box[3] - s.box[1]) * scale, (s.box[4] - s.box[2]) * scale
    local function dry(x, y) return map.owner_at(x, y) == n and map.far_at(x, y) > 2.5 * u end
    for try = 1, floor(max(240, min(2600, wide * tall / (size * size) * 9))) do
        local x, y = isle.x + s.box[1] * scale + roll() * wide, isle.y + s.box[2] * scale + roll() * tall
        local rx, ry = (x - isle.x) / scale, (y - isle.y) / scale
        local high = relief(rx * 2.7 + 9, ry * 2.7 + 9) * 0.55 + relief(rx * 6.1 + 20, ry * 6.1 + 4) * 0.45
        local kind = high > 0.53 and kinds[1] or high < 0.46 and kinds[2]
        local reach = kind == kinds[1] and 1 or 0.75
        local good = kind and s.along(rx, ry) < book.read - (book.read < 1 and 0.05 or 0)
            and dry(x, y) and dry(x - size * 0.6 * reach, y) and dry(x + size * 0.65 * reach, y) and dry(x, y - size * 0.6 * reach) and dry(x, y - size * 1.3 * reach)
        for _, p in ipairs(good and route or {}) do
            if abs(p[1] - x) < size * 0.6 * reach + 3 * u and p[2] - y < 5 * u and p[2] - y > -size * 1.15 * reach - 3 * u then good = false break end
        end
        for _, o in ipairs(good and spots or {}) do
            local near = size * (kind == o.kind and 0.88 or 1.05) * (reach < 1 and o.reach < 1 and 0.8 or 1)
            if (o.x - x) ^ 2 + ((o.y - y) * 1.5) ^ 2 < near * near then good = false break end
        end
        if good then spots[#spots + 1] = { x = x, y = y, kind = kind, reach = reach, size = size * min(1.12, 0.62 + high * 0.75) } end
        if try % 200 == 0 then pause() end
    end
    table.sort(spots, function(a, b) if a.y ~= b.y then return a.y < b.y end return a.x < b.x end)
    for i, p in ipairs(spots) do
        Stamps[p.kind](ink, p.x, p.y, kinds[1] == p.kind and p.size or size, u, roll)
        if i % 24 == 0 then pause() end
    end
end

-- Where the way through a book ends: a cross or a flag. A large island gets larger marks, by v. The boxes are what is black in them: the cross, or pole and cloth.
local function last_mark(isle, u)
    local v, flag = u * max(1, min(1.6, isle.scale / (95 * u))), isle.flag
    local x, y = isle.shape.at(isle.book.read)
    x, y = isle.x + x * isle.scale, isle.y + y * isle.scale
    local size = (flag and 9 or 4.6) * v
    return { stamp = flag and Stamps.flag or Stamps.cross, x = x, y = y, size = size, v = v,
        boxes = flag and { { x, y - 1.5 * size, x, y }, { x, y - 1.5 * size, x + size, y - 0.8 * size } } or { { x - size, y - size, x + size, y + size } } }
end

-- The way through the book: a dotted line, a small tent for a day, a large dark one for a week, and how it ended. Adds the tents of the weeks to a list.
local function draw_way(ink, isle, u, week_tents)
    local s, book, scale, mark = isle.shape, isle.book, isle.scale, last_mark(isle, u)
    local v = mark.v
    local function at(t) local x, y = s.at(t); return isle.x + x * scale, isle.y + y * scale end
    local long, px, py = 0, at(0)
    for k = 1, 60 do
        local x, y = at(k / 60 * book.read)
        long, px, py = long + sqrt((x - px) ^ 2 + (y - py) ^ 2), x, y
    end
    local dots = max(3, floor(long / (5.6 * v)))
    for k = 0, dots do
        local x, y = at(k / dots * book.read)
        ink:disc(x, y, 1.9 * v, 255); ink:disc(x, y, 1.05 * v, 0)
    end
    local weeks, days = floor(book.days / 7), book.days % 7
    local room = max(0, floor(long / (13 * v)) - 1)
    weeks = min(weeks, room); days = min(days, room - weeks)
    for k = 1, weeks + days do
        local x, y = at(book.read * k / (weeks + days + 1))
        local tent = { x = x, y = y + 1.5 * v, size = (k <= weeks and 4.8 or 3.1) * v }
        Stamps.tent(ink, tent.x, tent.y, tent.size, v, k <= weeks and Stamps.WEEK or nil)
        if k <= weeks then week_tents[#week_tents + 1] = tent end
    end
    mark.stamp(ink, mark.x, mark.y, mark.size, v)
end

-- How far a point lies outside a box.
local function beyond(box, x, y) return sqrt(max(0, box[1] - x, x - box[3]) ^ 2 + max(0, box[2] - y, y - box[4]) ^ 2) end

-- The way over the sea from book to book: from the last mark in the one to the landing place of the next. Returns its legs, each with the places of its dots.
local function draw_route(ink, map, isles, route, u, pause)
    local find, isle_of, all, marks, legs = Voyage.pilot(map, u, pause), {}, {}, {}, {}
    for n, isle in ipairs(isles) do
        isle_of[isle.book], isle.number = isle, n
        for _, box in ipairs(isle.shape and last_mark(isle, u).boxes or {}) do marks[#marks + 1] = box end -- of a book barely begun, the flag flies over the water
    end
    local function place(isle, t)
        if not isle.shape then return { isle.x, isle.y } end
        local x, y = isle.shape.at(t)
        return { isle.x + x * isle.scale, isle.y + y * isle.scale }
    end
    local function free(x, y)
        if map.owner_at(x, y) ~= 0 or map.quiet_at(x, y) or map.far_at(x, y) < 3 * u then return false end
        for _, p in ipairs(all) do if (p[1] - x) ^ 2 + (p[2] - y) ^ 2 < (5 * u) ^ 2 then return false end end
        for _, box in ipairs(marks) do if beyond(box, x, y) < 4.5 * u then return false end end
        return true
    end
    for i, isle in ipairs(isles) do all[i] = place(isle, 0) end -- the ways through the books begin there, with a dot of their own
    for i = 2, #route do
        local here, there = isle_of[route[i - 1]], isle_of[route[i]]
        local leg, behind = { from = here.book, to = there.book, dots = {} }, 7 * u
        local way, shore = find(place(here, here.book.read), place(there, 0), here.shape and here.number or 0), 1
        for k, p in ipairs(way) do if map.owner_at(p[1], p[2]) == here.number then shore = k end end -- lakes on the way to it are no sea
        for k = shore + 1, #way do
            local p, q = way[k - 1], way[k]
            local long = sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2)
            local pieces = ceil(long / u)
            for piece = 1, pieces do -- a dot as soon as there is room for one, so that even the shortest crossing shows
                local x, y = p[1] + (q[1] - p[1]) * piece / pieces, p[2] + (q[2] - p[2]) * piece / pieces
                behind = behind + long / pieces
                if behind >= 7 * u and free(x, y) then
                    ink:disc(x, y, 2.7 * u, 255); ink:disc(x, y, 1.15 * u, 0)
                    leg.dots[#leg.dots + 1] = { x, y }; all[#all + 1] = leg.dots[#leg.dots]
                    behind = 0
                end
            end
        end
        legs[#legs + 1] = leg
        pause()
    end
    return legs
end

-- A place for the emblem of each book whose kind is known: in open water beside its name or else below it, and always much closer to that name than to any other.
-- Nothing makes room for an emblem. Where there is no such place, the book goes without.
local function find_berths(map, isles, boxes, edge, look, w, h, pause)
    local u, size, taken, found = look.u, look.px * (#isles > 16 and 1.45 or 1.62), { unpack(boxes) }, {}
    local water = 2 * u -- at least so much of it lies between an emblem and anything else
    local function open_water(b)
        for y = b[2], b[4] + map.step, map.step do for x = b[1], b[3] + map.step, map.step do
            local px, py = min(x, b[3]), min(y, b[4])
            if map.owner_at(px, py) ~= 0 or map.far_at(px, py) < 3 * u + 0.71 * map.step then return false end -- the shore may be nearer to the point than to the middle of its cell
        end end
        return true
    end
    local function fits(b, isle)
        if b[1] < edge or b[2] < edge or b[3] > w - 1 - edge or b[4] > h - 1 - edge then return false end
        for _, o in ipairs(taken) do if b[1] < o[3] + water and b[3] > o[1] - water and b[2] < o[4] + water and b[4] > o[2] - water then return false end end
        local x, y = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
        local own = beyond(isle.name, x, y)
        for _, other in ipairs(isles) do if other ~= isle and beyond(other.name, x, y) < 1.7 * own then return false end end
        return open_water(b)
    end
    for _, isle in ipairs(isles) do
        local name, draw = isle.name, Emblems[isle.book.kind]
        local around = draw and draw(nil, 0, 0, size) -- its box, if it stood at 0, 0
        local function try(x, y)
            x, y = floor(x + 0.5), floor(y + 0.5)
            local box = { x + around[1], y + around[2], x + around[3], y + around[4] }
            if not fits(box, isle) then return false end
            found[#found + 1] = { book = isle.book, x = x, y = y, size = size, box = box }
            taken[#taken + 1] = box
            return true
        end
        local function moor()
            local level = (name[2] + name[4] - around[2] - around[4]) / 2
            for further = 0, 0.45, 0.15 do for _, lower in ipairs{ 0, 0.2, 0.4, -0.2 } do
                local gap, y = (0.2 + further) * size, level + lower * size
                if try(name[1] - gap - around[3], y) or try(name[3] + gap - around[1], y) then return end
            end end
            for _, aside in ipairs{ 0, -0.25, 0.25 } do
                if try((name[1] + name[3]) / 2 + aside * (name[3] - name[1]), name[4] + water + 0.6 - around[2]) then return end
            end
        end
        if draw then moor(); pause() end
    end
    return found
end

-- Whatever lives where nobody has read yet: up to three kinds, each once, where the sea is widest.
local function find_creatures(map, boxes, w, h, margin, largest, u, roll, pause)
    local kinds, found = {}, {}
    for i, name in ipairs(Stamps.creatures) do table.insert(kinds, floor(roll() * i) + 1, name) end
    local edge, stride = margin * 0.8, 3 * map.step
    for _, name in ipairs(kinds) do
        local best = { room = 0 }
        for y = edge + 20 * u, h - edge - 20 * u, stride do
            for x = edge + 20 * u, w - edge - 20 * u, stride do
                local room = min(x - edge, w - 1 - edge - x, (y - edge) * 1.3, (h - 1 - edge - y) * 1.3, map.far_at(x, y) - 8 * u)
                if room > best.room and map.owner_at(x, y) == 0 then
                    for _, b in ipairs(boxes) do
                        local dx, dy = max(0, b[1] - x, x - b[3]), max(0, b[2] - y, y - b[4])
                        room = min(room, sqrt(dx * dx + (dy * 1.35) ^ 2) - 3 * u)
                        if room <= best.room then break end
                    end
                    for _, c in ipairs(found) do room = min(room, sqrt((x - c.at_x) ^ 2 + (y - c.at_y) ^ 2) - c.room * 1.6) end
                    if room > best.room then best = { at_x = x, at_y = y, room = room } end
                end
            end
            if floor(y / stride) % 16 == 0 then pause() end
        end
        local size = min(largest, best.room / 2.05)
        if size < 10.5 * u then break end
        best.name, best.size, best.x, best.y = name, size, best.at_x - size * 0.1, best.at_y + size * 0.5
        best.box = { best.x - size * 1.75, best.y - size * 1.65, best.x + size * 2.1, best.y + size * 0.4 }
        found[#found + 1] = best
    end
    return found
end

-- job: sheet (from the logbook; a route is drawn if it has one, and an emblem for every book that has a kind. A cross marks the finished books and a flag the others, with flag_when_done the other way round), w, h, measure(text, px, style) giving the width of a text, and pause(), called often.
-- Returns the drawing and, apart from it, the texts: letters are the business of whoever has fonts.
function Chart.draw(job)
    local sheet, w, h, pause = job.sheet, job.w, job.h, job.pause or function() end
    local u = unit(w, h)
    local ink, margin = Chart.frame(w, h)
    pause()
    local items, scale, places, plate, texts, look = plan_sheet(sheet, w, h, margin, u, job.measure, pause)
    local isles, boxes, names, weeks, ship, compass = {}, { plate }, {}, {}, nil, nil
    for i, item in ipairs(items) do
        local left, top = places[i][1], places[i][2]
        if item.compass then
            local bw, bh = item.box()
            compass = { x = left + bw / 2, y = top + bh / 2 + item.compass * 0.1, r = item.compass }
            boxes[#boxes + 1] = { left, top, left + bw, top + bh }
        else
            local plan = item.plan(scale)
            local isle = { book = item.book, shape = item.shape, scale = plan.scale, x = left - plan.x1, y = top - plan.y1,
                flag = (item.book.status == "complete") == (sheet.flag_when_done or false),
                box = { left, top, left + plan.x2 - plan.x1, top + plan.y2 - plan.y1 } }
            local nx, ny = isle.x + plan.name_x, isle.y + plan.name_y
            for k, line in ipairs(item.lines) do
                texts[#texts + 1] = { text = line, x = floor(nx + 0.5), y = floor(ny + (k - 1) * look.px * 1.18 + 0.5), px = look.px, style = "name" }
            end
            names[#names + 1] = { nx - item.name_w / 2 - 2 * u, ny - 1 * u, nx + item.name_w / 2 + 2 * u, ny + item.name_h }
            isle.name = names[#names]
            boxes[#boxes + 1] = isle.name
            if item.shape then
                local s, read = item.shape, item.book.read
                function isle.known(x, y) return read >= 1 or s.along((x - isle.x) / isle.scale, (y - isle.y) / isle.scale) <= read end
                isle.loops = {}
                each_loop(item.shape, function(loop)
                    local on_paper = {}
                    for k, p in ipairs(loop) do on_paper[k] = { isle.x + p[1] * isle.scale, isle.y + p[2] * isle.scale } end
                    isle.loops[#isle.loops + 1] = smooth(on_paper, 3.4 * u)
                end)
            else
                local r = look.wreck
                boxes[#boxes + 1] = { isle.x - 1.7 * r, isle.y - 1.6 * r, isle.x + 1.7 * r, isle.y + r }
                names[#names + 1] = boxes[#boxes]
            end
            if plan.ship_x then
                ship = { x = isle.x + plan.ship_x, y = isle.y + plan.ship_y, size = look.ship, bow = item.shape.heading[1] >= 0 and 1 or -1 }
                boxes[#boxes + 1] = { ship.x - ship.size * 1.6, ship.y - ship.size * 1.7, ship.x + ship.size * 1.6, ship.y + ship.size }
                names[#names + 1] = boxes[#boxes]
            end
            isles[#isles + 1] = isle
        end
        pause()
    end
    names[#names + 1] = { plate[1] - 3 * u, plate[2] - 3 * u, plate[3] + 3 * u, plate[4] + 3 * u }
    names[#names + 1] = { compass.x - compass.r, compass.y - compass.r * 1.2, compass.x + compass.r, compass.y + compass.r }
    local map = survey(isles, names, w, h, margin, u, pause)
    local roll = Dice.new(Dice.hash(sheet.year .. sheet.part))
    local creatures = find_creatures(map, boxes, w, h, margin, look.creature, u, roll, pause)
    for _, c in ipairs(creatures) do map.hush(c.box); boxes[#boxes + 1] = c.box end
    local emblems = find_berths(map, isles, boxes, margin * 0.8, look, w, h, pause)
    for _, e in ipairs(emblems) do map.hush{ e.box[1] - 1.5 * u, e.box[2] - 1.5 * u, e.box[3] + 1.5 * u, e.box[4] + 1.5 * u } end
    draw_winds(ink, map, compass, margin, u)
    pause()
    draw_ripples(ink, map, u, roll, pause)
    local route = sheet.route and draw_route(ink, map, isles, sheet.route, u, pause)
    for n, isle in ipairs(isles) do
        if isle.shape then
            draw_land(ink, map, isle, n, u, pause); pause()
            draw_way(ink, isle, u, weeks); pause()
            draw_coast(ink, isle, u) -- last, so nothing can cover it
        else
            Stamps.wreck(ink, isle.x, isle.y, look.wreck, u)
        end
        pause()
    end
    if ship then Stamps.ship(ink, ship.x, ship.y, ship.size, u, ship.bow) end
    for _, c in ipairs(creatures) do Stamps[c.name](ink, c.x, c.y, c.size, u) end
    for _, e in ipairs(emblems) do Emblems[e.book.kind](ink, e.x, e.y, e.size) end
    Stamps.compass(ink, compass.x, compass.y, compass.r, u)
    Stamps.plate(ink, plate[1], plate[2], plate[3], plate[4], u)
    return {
        ink = ink, texts = texts, isles = isles, weeks = weeks, ship = ship, compass = compass, creatures = creatures, emblems = emblems, route = route, margin = margin,
        land = function(x, y) return map.owner_at(x, y) ~= 0 end,
        book_at = function(x, y)
            for _, things in ipairs{ emblems, isles } do for _, thing in ipairs(things) do
                if beyond(thing.box, x, y) == 0 then return thing.book end
            end end
        end,
    }
end

return Chart
