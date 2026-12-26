local T = ...
local Isle = require("portolan/isle")

-- A few hundred different books: rare shapes must hold too.
local many = {}
for i = 1, 300 do many[i] = Isle.of("Book " .. i, "Author " .. i % 40) end

local function area(loop)
    local sum = 0
    for i = 1, #loop do
        local p, q = loop[i], loop[i % #loop + 1]
        sum = sum + p[1] * q[2] - q[1] * p[2]
    end
    return math.abs(sum) / 2
end

local function inside(loop, x, y)
    local odd = false
    for i = 1, #loop do
        local p, q = loop[i], loop[i % #loop + 1]
        if (p[2] <= y) ~= (q[2] <= y) and x < p[1] + (y - p[2]) / (q[2] - p[2]) * (q[1] - p[1]) then odd = not odd end
    end
    return odd
end

T.test("a book keeps its island: these marks must never change between versions", function()
    -- A new version that moves a coast, a landing place or a landscape takes away the island somebody already knows.
    T.equal(Isle.mark(Isle.of("Dracula", "Bram Stoker")), "89a5b6bc")
    T.equal(Isle.mark(Isle.of("Война и мир", "Лев Толстой")), "20a262fc")
    T.equal(Isle.mark(Isle.of("Untitled", nil)), "f03cac17")
end)

T.test("another book, or the same title by someone else, is another island", function()
    local seen = {}
    for i, s in ipairs(many) do
        local m = Isle.mark(s)
        T.ok(not seen[m], ("books %s and %d look the same"):format(tostring(seen[m]), i))
        seen[m] = i
    end
    T.ok(Isle.mark(Isle.of("Poems", "A")) ~= Isle.mark(Isle.of("Poems", "B")))
end)

T.test("every island has the same land area, so size on the map can mean pages", function()
    for _, s in ipairs(many) do
        local land = area(s.coast)
        for _, islet in ipairs(s.islets) do land = land + area(islet) end
        for _, lake in ipairs(s.lakes) do land = land - area(lake) end
        T.ok(math.abs(land - 1) < 1e-6, "land is " .. land)
    end
end)

T.test("no crumbs: small rocks and puddles would print as blots", function()
    for _, s in ipairs(many) do
        T.ok(#s.islets <= 2 and #s.lakes <= 1, "too many pieces")
        for _, loop in ipairs(s.islets) do T.ok(area(loop) >= 0.006, "islet of " .. area(loop)) end
        for _, loop in ipairs(s.lakes) do T.ok(area(loop) >= 0.006, "lake of " .. area(loop)) end
    end
end)

T.test("the box holds every point of the land", function()
    for _, s in ipairs(many) do
        local loops = { s.coast }
        for _, l in ipairs(s.islets) do loops[#loops + 1] = l end
        for _, loop in ipairs(loops) do for _, p in ipairs(loop) do
            T.ok(p[1] >= s.box[1] and p[2] >= s.box[2] and p[1] <= s.box[3] and p[2] <= s.box[4], "point outside the box")
        end end
    end
end)

T.test("no coast is cut off straight, as it would be where the terrain grid ends", function()
    T.ok(Isle.of("Dracula", "Bram Stoker").spare > 1, "Dracula reaches the edge of the grid")
    for i, s in ipairs(many) do T.ok(s.spare > 1, ("book %d reaches the edge of the grid"):format(i)) end
end)

T.test("islands stay compact enough to pack on a sheet", function()
    for i, s in ipairs(many) do
        local w, h = s.box[3] - s.box[1], s.box[4] - s.box[2]
        T.ok(w < 2.2 and h < 2.0, ("book %d is %.2f x %.2f"):format(i, w, h))
    end
end)

T.test("the way across never leaves the land", function()
    for i, s in ipairs(many) do
        for k = 1, 100 do -- 0 is the landing place, on the shore itself
            local x, y = s.at(k / 100)
            T.ok(inside(s.coast, x, y), ("book %d at %d%% is in the sea"):format(i, k))
            for _, lake in ipairs(s.lakes) do T.ok(not inside(lake, x, y), ("book %d at %d%% is in the lake"):format(i, k)) end
        end
    end
end)

T.test("the way is long enough to show progress on", function()
    for i, s in ipairs(many) do
        local ax, ay = s.at(0)
        local bx, by = s.at(1)
        local d = math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
        T.ok(d > 0.7, ("book %d: %.2f"):format(i, d))
    end
end)

T.test("explored land grows with the share read, from the landing place", function()
    for _, s in ipairs(many) do
        T.ok(math.abs(s.along(s.at(0)) - 0) < 1e-6, "landing place")
        T.ok(math.abs(s.along(s.at(1)) - 1) < 1e-6, "end of the way")
        local before = -1
        for k = 0, 10 do
            local now = s.along(s.at(k / 10))
            T.ok(now > before, "goes back"); before = now
        end
    end
end)

T.test("books by one author share a landscape", function()
    T.equal(Isle.of("Emma", "Jane Austen").land, Isle.of("Persuasion", "Jane Austen").land)
    local kinds, n = {}, 0
    for _, s in ipairs(many) do if not kinds[s.land] then kinds[s.land] = true; n = n + 1 end end
    T.equal(n, Isle.LANDSCAPES, "landscapes seen among 40 authors")
end)
