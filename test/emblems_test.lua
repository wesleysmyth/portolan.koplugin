local T = ...
local Emblems = require("portolan/emblems")
local Ink = require("portolan/ink")
local Kinds = require("portolan/kinds")

local SMALLEST, USUAL, LARGE = 19, 26, 40 -- on a screen of 600 x 800, 758 x 1024 and 1264 x 1680

local function drawn(kind, size, x, y)
    local ink = Ink.new(120, 120)
    Emblems[kind](ink, x or 60, y or 60, size)
    return ink
end

T.test("every kind of book has an emblem, and there is none without a kind", function()
    for kind in pairs(Kinds.names) do T.ok(Emblems[kind], "none for " .. kind) end
    for kind in pairs(Emblems) do T.ok(Kinds.names[kind], "nobody ever sees " .. kind) end
end)

T.test("the chart knows exactly how much room an emblem takes, so it neither touches a name nor lies far from it", function()
    for kind in pairs(Kinds.names) do
        for _, size in ipairs{ SMALLEST, USUAL, LARGE } do for _, at in ipairs{ { 60, 60 }, { 60.5, 59.3 } } do
            local ink, box, points = drawn(kind, size, at[1], at[2]), Emblems[kind](nil, at[1], at[2], size), 0
            local x1, y1, x2, y2 = 1e9, 1e9, -1e9, -1e9
            for y = 0, 119 do for x = 0, 119 do
                local tone = ink.px[y * 120 + x]
                if tone < 250 then x1, y1, x2, y2 = math.min(x1, x), math.min(y1, y), math.max(x2, x), math.max(y2, y) end
                if tone < 128 then points = points + 1 end
            end end
            local name = ("%s of %d at %.1f"):format(kind, size, at[1])
            T.ok(x1 >= box[1] and y1 >= box[2] and x2 <= box[3] and y2 <= box[4], name .. " reaches further than it says")
            T.ok(math.max(x1 - box[1], y1 - box[2], box[3] - x2, box[4] - y2) < 2, name .. " says it needs more room than it does")
            T.ok(math.max(x2 - x1, y2 - y1) > 0.8 * size and math.max(x2 - x1, y2 - y1) < 1.3 * size, name .. " is not of the size that was asked for")
            local share = points / (size * size)
            T.ok(share > 0.07 and share < 0.5, ("%s is %.0f%% black"):format(name, 100 * share))
        end end
    end
end)

T.test("no two of them look alike, even at the smallest size", function()
    local list = {}
    for kind in pairs(Kinds.names) do list[#list + 1] = kind end
    table.sort(list)
    for i, a in ipairs(list) do for k = i + 1, #list do
        local one, other, apart, ink = drawn(a, SMALLEST), drawn(list[k], SMALLEST), 0, 0
        for p = 0, 120 * 120 - 1 do
            apart = apart + math.abs(one.px[p] - other.px[p])
            ink = ink + (255 - one.px[p]) + (255 - other.px[p])
        end
        -- The hourglass and the flask have 0.43, and one can still tell them apart. All others are further from each other.
        T.ok(apart / ink > 0.42, ("%s and %s share too much: %.2f"):format(a, list[k], apart / ink))
    end end
end)
