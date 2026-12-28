-- A year of somebody who only reads classics: shows what a chart looks like before there is one's own.
local Sample = {}

local LOVE, CRIME = "Love stories", "Detective and mystery stories"
local YEAR = { -- title, author, pages, days, share read, KOReader's status; and what Project Gutenberg's catalogue says about it
    { "Dracula", "Bram Stoker", 418, 14, tags = "Horror tales" }, { "The Time Machine", "H. G. Wells", 118, 3, tags = "Science fiction" }, { "Pride and Prejudice", "Jane Austen", 432, 17, tags = LOVE },
    { "Treasure Island", "Robert Louis Stevenson", 311, 8, tags = "Sea stories" }, { "Ulysses", "James Joyce", 783, 9, 0.11, "abandoned" }, { "Frankenstein", "Mary Shelley", 280, 10, tags = "Horror tales" },
    { "The War of the Worlds", "H. G. Wells", 192, 6, tags = "Science fiction" }, { "Jane Eyre", "Charlotte Brontë", 532, 21, tags = LOVE }, { "The Hound of the Baskervilles", "Arthur Conan Doyle", 256, 5, tags = CRIME },
    { "Emma", "Jane Austen", 474, 19, tags = LOVE }, { "Heart of Darkness", "Joseph Conrad", 112, 4 }, { "Great Expectations", "Charles Dickens", 544, 24 },
    { "A Study in Scarlet", "Arthur Conan Doyle", 145, 3, tags = CRIME }, { "Kidnapped", "Robert Louis Stevenson", 276, 7, tags = "Historical fiction" }, { "Moby-Dick", "Herman Melville", 720, 26, 0.58, "reading", tags = "Sea stories" },
}

-- The same three tables that the real statistics give.
function Sample.tables(year, with_keywords)
    local books, days, states = {}, {}, {}
    local today = os.time{ year = year, month = 1, day = 6, hour = 12 }
    for id, b in ipairs(YEAR) do
        local share = b[5] or 1
        books[id] = { id = id, title = b[1], authors = b[2], pages = b[3], read_pages = math.floor(b[3] * share), md5 = "sample-" .. id }
        states[books[id].md5] = { status = b[6] or "complete", percent = share, keywords = with_keywords and b.tags or nil }
        for n = 1, b[4] do
            days[#days + 1] = { id = id, day = os.date("%Y-%m-%d", today), seconds = math.floor(b[3] * share * 75 / b[4]), last = today }
            today = today + 86400 * (n % 3 == 0 and 2 or 1)
        end
    end
    return books, days, states
end

return Sample
