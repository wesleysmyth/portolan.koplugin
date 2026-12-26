-- Finds the lines where a grid of numbers crosses zero (marching squares).
local floor = math.floor

local Contour = {}

-- Which sides of a cell a line joins, by which corners lie above zero (1 top left, 2 top right, 4 bottom right, 8 bottom left).
-- Sides: 1 top, 2 right, 3 bottom, 4 left. Walking from the first to the second keeps the high ground on the right hand.
local JOINS = {
    { { 1, 4 } }, { { 2, 1 } }, { { 2, 4 } }, { { 3, 2 } }, { { 1, 4 }, { 3, 2 } }, { { 3, 1 } }, { { 3, 4 } },
    { { 4, 3 } }, { { 1, 3 } }, { { 2, 1 }, { 4, 3 } }, { { 2, 3 } }, { { 4, 2 } }, { { 1, 2 } }, { { 4, 1 } },
}

-- Where the line crosses one side of the cell at x, y, and a number for that grid edge.
local function cross(side, x, y, i, wide, tl, tr, bl, br)
    if side == 1 then return x + tl / (tl - tr), y, i * 2 end
    if side == 2 then return x + 1, y + tr / (tr - br), (i + 1) * 2 + 1 end
    if side == 3 then return x + bl / (bl - br), y + 1, (i + wide) * 2 end
    return x, y + tl / (tl - bl), i * 2 + 1
end

-- Calls visit(ax, ay, bx, by, a, b) for each piece of line inside one cell. a and b name the two crossed grid edges.
function Contour.cell(grid, wide, x, y, visit)
    local i = y * wide + x
    local tl, tr, bl, br = grid[i], grid[i + 1], grid[i + wide], grid[i + wide + 1]
    local case = (tl > 0 and 1 or 0) + (tr > 0 and 2 or 0) + (br > 0 and 4 or 0) + (bl > 0 and 8 or 0)
    if case == 0 or case == 15 then return end
    for _, join in ipairs(JOINS[case]) do
        local ax, ay, a = cross(join[1], x, y, i, wide, tl, tr, bl, br)
        local bx, by, b = cross(join[2], x, y, i, wide, tl, tr, bl, br)
        visit(ax, ay, bx, by, a, b)
    end
end

-- All closed lines of a grid whose rim lies below zero. Each is a list of { x, y }.
function Contour.loops(grid, wide, high)
    local after, point, order = {}, {}, {}
    local function visit(ax, ay, _, _, a, b)
        after[a], point[a], order[#order + 1] = b, { ax, ay }, a
    end
    for y = 0, high - 2 do for x = 0, wide - 2 do Contour.cell(grid, wide, x, y, visit) end end
    local loops = {}
    for _, start in ipairs(order) do
        if after[start] then
            local loop, at = {}, start
            while after[at] do
                loop[#loop + 1] = point[at]
                at, after[at] = after[at], nil
            end
            loops[#loops + 1] = loop
        end
    end
    return loops
end

-- Above zero for the shore of land, below zero for the shore of a lake.
function Contour.area(loop)
    local sum = 0
    for i = 1, #loop do
        local p, q = loop[i], loop[i % #loop + 1]
        sum = sum + p[1] * q[2] - q[1] * p[2]
    end
    return sum / 2
end

-- Calls span(y, x1, x2) for each run of whole numbers x1..x2 inside the loops (a loop inside another is a hole).
function Contour.rows(loops, y1, y2, span)
    local rows = {}
    for y = y1, y2 do rows[y] = {} end
    for _, loop in ipairs(loops) do
        local p = loop[#loop]
        for i = 1, #loop do
            local q = loop[i]
            local from, to = p, q
            if from[2] > to[2] then from, to = to, from end
            for y = math.max(y1, math.ceil(from[2])), math.min(y2, math.ceil(to[2]) - 1) do
                local xs = rows[y]
                xs[#xs + 1] = from[1] + (y - from[2]) / (to[2] - from[2]) * (to[1] - from[1])
            end
            p = q
        end
    end
    for y = y1, y2 do
        local xs = rows[y]
        table.sort(xs)
        for i = 1, #xs - 1, 2 do
            local a, b = math.ceil(xs[i]), floor(xs[i + 1])
            if a <= b then span(y, a, b) end
        end
    end
end

function Contour.inside(loop, x, y)
    local odd, p = false, loop[#loop]
    for i = 1, #loop do
        local q = loop[i]
        if (p[2] <= y) ~= (q[2] <= y) and x < p[1] + (y - p[2]) / (q[2] - p[2]) * (q[1] - p[1]) then odd = not odd end
        p = q
    end
    return odd
end

return Contour
