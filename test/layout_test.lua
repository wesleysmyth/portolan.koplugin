local T = ...
local Layout = require("portolan/layout")
local Dice = require("portolan/dice")

-- Boxes like those of real islands: the land grows with the scale, the name below it does not.
local function sheet(n, seed)
    local roll, items = Dice.new(seed), {}
    for i = 1, n do
        local size, wide, tall, name = 0.5 + roll(), 1.1 + roll() * 0.8, 1.0 + roll() * 0.6, 50 + roll() * 120
        items[i] = { box = function(k) return math.max(size * wide * k, name) + 14, size * tall * k + 40 end }
    end
    return items
end

local papers = { { 758, 1024 }, { 1264, 1680 }, { 1680, 1264 }, { 600, 800 } }
local results = {}
for _, paper in ipairs(papers) do
    for _, n in ipairs{ 1, 2, 3, 7, 15, 40 } do
        for seed = 1, 4 do
            if n <= 15 or paper[1] * paper[2] > 7e5 then
                local area = { 40, 40, paper[1] - 40, paper[2] - 40 }
                local fixed = { { 40, 40, 40 + paper[1] * 0.35, 40 + paper[2] * 0.09 } }
                local items = sheet(n, seed)
                local t0 = os.clock()
                local scale, places = Layout.pack(items, area, fixed)
                local boxes = {}
                for i, p in ipairs(places or {}) do
                    local w, h = items[i].box(scale)
                    boxes[i] = { p[1], p[2], p[1] + w, p[2] + h }
                end
                results[#results + 1] = { name = ("%d on %dx%d, seed %d"):format(n, paper[1], paper[2], seed), n = n, scale = scale,
                    boxes = boxes, area = area, fixed = fixed, time = os.clock() - t0 }
            end
        end
    end
end

local function touch(a, b) return a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01 end

if os.getenv("SHOW") then
    for _, r in ipairs(results) do
        local used, fixed = 0, r.fixed[1]
        for _, b in ipairs(r.boxes) do used = used + (b[3] - b[1]) * (b[4] - b[2]) end
        print(("%-32s %3.0f%% %.3f s"):format(r.name, 100 * used / ((r.area[3] - r.area[1]) * (r.area[4] - r.area[2]) - (fixed[3] - fixed[1]) * (fixed[4] - fixed[2])), r.time))
    end
end

T.test("every book gets a place", function()
    for _, r in ipairs(results) do T.ok(r.scale and #r.boxes == r.n, r.name) end
end)

T.test("no two books touch, names included", function()
    for _, r in ipairs(results) do
        for i, a in ipairs(r.boxes) do
            for j = i + 1, #r.boxes do T.ok(not touch(a, r.boxes[j]), ("%s: %d and %d"):format(r.name, i, j)) end
        end
    end
end)

T.test("nothing lies on the title or outside the frame", function()
    for _, r in ipairs(results) do
        for i, b in ipairs(r.boxes) do
            T.ok(not touch(b, r.fixed[1]), r.name .. ": on the title, " .. i)
            T.ok(b[1] >= r.area[1] - 0.01 and b[2] >= r.area[2] - 0.01 and b[3] <= r.area[3] + 0.01 and b[4] <= r.area[4] + 0.01,
                r.name .. ": outside, " .. i)
        end
    end
end)

T.test("the islands are large: a map of dots would satisfy everything above", function()
    for _, r in ipairs(results) do
        local used, fixed = 0, r.fixed[1]
        for _, b in ipairs(r.boxes) do used = used + (b[3] - b[1]) * (b[4] - b[2]) end
        local free = (r.area[3] - r.area[1]) * (r.area[4] - r.area[2]) - (fixed[3] - fixed[1]) * (fixed[4] - fixed[2])
        local want = r.n >= 40 and 0.6 or r.n >= 7 and 0.45 or 0.33
        T.ok(used / free >= want, ("%s: only %.0f%% used"):format(r.name, 100 * used / free))
    end
end)

T.test("books read one after the other are neighbours, so the map can be read as a voyage", function()
    for _, r in ipairs(results) do
        if r.n >= 7 then
            local function far(a, b) return math.sqrt((a[1] + a[3] - b[1] - b[3]) ^ 2 + (a[2] + a[4] - b[2] - b[4]) ^ 2) / 2 end
            local next_to, any, pairs_seen = 0, 0, 0
            for i = 2, r.n do next_to = next_to + far(r.boxes[i - 1], r.boxes[i]) / (r.n - 1) end
            for i = 1, r.n do for j = i + 1, r.n do any = any + far(r.boxes[i], r.boxes[j]); pairs_seen = pairs_seen + 1 end end
            local want = ({ [7] = 0.8, [15] = 0.6, [40] = 0.45 })[r.n]
            T.ok(next_to < want * any / pairs_seen, ("%s: next %.0f, any %.0f"):format(r.name, next_to, any / pairs_seen))
        end
    end
end)

T.test("names too large for the paper give no answer instead of a broken one", function()
    local huge = {}
    for i = 1, 30 do huge[i] = { box = function(k) return 400 + k, 300 + k end } end
    T.equal(Layout.pack(huge, { 0, 0, 758, 1024 }, {}), nil)
end)

T.test("a few books leave open sea around them", function()
    for _, r in ipairs(results) do
        if r.n <= 3 then
            local used = 0
            for _, b in ipairs(r.boxes) do used = used + (b[3] - b[1]) * (b[4] - b[2]) end
            local share = used / (r.area[3] - r.area[1]) / (r.area[4] - r.area[2])
            T.ok(share < 0.6, ("%s: %.0f%% of the paper"):format(r.name, 100 * share))
        end
    end
end)

T.test("placing 40 books is quick", function()
    for _, r in ipairs(results) do T.ok(r.time < 0.15, ("%s: %.2f s"):format(r.name, r.time)) end
end)
