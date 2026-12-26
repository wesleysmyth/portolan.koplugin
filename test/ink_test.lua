local T = ...
local Ink = require("portolan/ink")

local function sum(ink)
    local n = 0
    for i = 0, ink.w * ink.h - 1 do n = n + (255 - ink.px[i]) / 255 end
    return n
end

local function near(got, want, slack, what)
    T.ok(math.abs(got - want) <= slack, ("%s: got %.2f, want %.2f"):format(what, got, want))
end

T.test("paper is white", function() T.equal(sum(Ink.new(20, 10)), 0) end)

T.test("a line lays down as much ink as its length times its width, at any angle", function()
    for turn = 0, 11 do
        local ink = Ink.new(100, 100)
        local a = turn * math.pi / 12
        ink:line(50 - 30 * math.cos(a), 50 - 30 * math.sin(a), 50 + 30 * math.cos(a), 50 + 30 * math.sin(a), 2)
        near(sum(ink), 60 * 2 + math.pi, 7, "ink at " .. turn * 15 .. " degrees")
    end
end)

T.test("a filled shape has soft edges and covers its area", function()
    local ink = Ink.new(60, 60)
    ink:fill({ { 10.5, 10.25 }, { 40.75, 14.5 }, { 25.25, 50.5 } }, 0)
    near(sum(ink), 0.5 * math.abs(30.25 * 40.25 - 14.75 * 4.25), 6, "ink")
    local grey = 0
    for i = 0, 3599 do if ink.px[i] > 20 and ink.px[i] < 235 then grey = grey + 1 end end
    T.ok(grey > 30, "only " .. grey .. " grey points on the edges")
end)

T.test("strokes that leave the paper are cut off, not wrapped or written elsewhere", function()
    local ink = Ink.new(30, 30)
    ink:line(-20, 15, 50, 15, 1)
    ink:fill({ { -5, 25 }, { 35, 25 }, { 35, 40 }, { -5, 40 } }, 0)
    ink:disc(-3, -3, 2, 0)
    near(sum(ink), 30 + 30 * 5, 32, "ink")
    T.equal(ink.px[0], 255, "corner")
end)

T.test("white covers what lies behind it", function()
    local ink = Ink.new(30, 30)
    ink:line(0, 15, 30, 15, 3)
    ink:fill({ { 10, 10 }, { 20, 10 }, { 20, 20 }, { 10, 20 } }, 255)
    T.equal(ink.px[15 * 30 + 15], 255, "middle")
    T.equal(ink.px[15 * 30 + 5], 0, "left of it")
end)

T.test("a bar is sharp on all four sides and stays on the paper", function()
    local ink = Ink.new(20, 20)
    ink:bar(3, 4, 8, 6)
    T.equal(sum(ink), 6 * 3, "ink"); T.equal(ink.px[4 * 20 + 3], 0, "corner"); T.equal(ink.px[4 * 20 + 9], 255, "beside it")
    ink:bar(-5, 15, 40, 40)
    T.equal(sum(ink), 6 * 3 + 20 * 5, "ink")
end)
