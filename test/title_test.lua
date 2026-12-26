local T = ...
local Title = require("portolan/title")

-- Every character ten wide: widths are easy to read off.
local function measure(text)
    local n = 0
    for _ in text:gmatch("[^\128-\191]") do n = n + 1 end
    return n * 10
end

local function fit(title, author, room) return table.concat(Title.fit(title, author, measure, room or 200), "|") end

T.test("a short title stays as it is", function()
    T.equal(fit("Dracula", "Bram Stoker"), "Dracula")
end)

T.test("shop remarks in brackets go, because they say nothing about the book", function()
    T.equal(fit("Emma (Penguin Classics) [Unabridged]"), "Emma")
end)

T.test("a title that is nothing but brackets keeps them", function()
    T.equal(fit("(untitled)"), "(untitled)")
end)

T.test("file names become readable", function()
    T.equal(fit("20000_Leagues_-_Jules_Verne", "Jules Verne"), "20000 Leagues")
end)

T.test("the author's name goes from either end, whatever its case", function()
    T.equal(fit("Kidnapped - robert louis stevenson", "Robert Louis Stevenson"), "Kidnapped")
    T.equal(fit("Robert Louis Stevenson - Kidnapped", "Robert Louis Stevenson"), "Kidnapped")
end)

T.test("a dash that does not name the author stays", function()
    T.equal(fit("Catch-22 - Part One", "Joseph Heller"), "Catch-22 - Part One")
end)

T.test("a title in two lines breaks where the lines come out most even", function()
    T.equal(fit("The Hound of the Baskervilles", nil, 200), "The Hound of|the Baskervilles")
end)

T.test("a subtitle stays while it fits, so volumes of a series can be told apart", function()
    T.equal(fit("Dune: Messiah", nil, 200), "Dune: Messiah")
end)

T.test("a subtitle goes before a word is cut", function()
    T.equal(fit("Walden: Or, Life in the Woods, and Other Writings of the Period", nil, 160), "Walden")
end)

T.test("what still does not fit ends in dots, and never in a third line", function()
    local lines = Title.fit("The Unbearable Slowness of Reading Very Long Titles in Bed", nil, measure, 160)
    T.equal(#lines, 2)
    T.ok(lines[2]:match("…$"), "ends in dots: " .. lines[2])
end)

T.test("dots follow a whole word where there is one", function()
    T.equal(fit("Strange Case of Dr Jekyll and Mr Hyde", nil, 170), "Strange Case of|Dr Jekyll and Mr…")
end)

T.test("no line is wider than the room, for any untidy title", function()
    for _, title in ipairs{ "Donaudampfschifffahrtsgesellschaftskapitän", "吾輩は猫である吾輩は猫である吾輩は猫である", "a b c d e f g h i j k l m n o p q r s t u v w x y z",
        "Alice's Adventures in Wonderland & Through the Looking-Glass: The Complete Illustrated Edition", "", "   ", "x" } do
        for room = 60, 300, 20 do
            local lines = Title.fit(title, nil, measure, room)
            T.ok(#lines >= 1 and #lines <= 2, #lines .. " lines")
            for _, l in ipairs(lines) do T.ok(measure(l) <= room, ("%q is %d wide, room %d"):format(l, measure(l), room)) end
        end
    end
end)

T.test("text without spaces breaks between characters, never inside one", function()
    local lines = Title.fit("吾輩は猫である", nil, measure, 50)
    T.equal(table.concat(lines), "吾輩は猫である")
    T.equal(#lines, 2)
end)

T.test("trimming works on characters: the last byte of a Chinese one can look like part of a dash", function()
    T.equal(fit("唯一"), "唯一")
    T.equal(fit("第一 (完整版)"), "第一")
    T.equal(fit("Emma – Jane Austen", "Jane Austen"), "Emma")
    T.equal(fit("Emma –"), "Emma")
end)

T.test("a book without a title says so", function()
    T.equal(fit("  "), "Untitled")
end)
