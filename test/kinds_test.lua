local T = ...
local Kinds = require("portolan/kinds")

-- Keywords as KOReader has them: one in each line. Every line of a list here is a book of its own.
local function each(list) for _, row in ipairs(list) do T.equal(Kinds.of(row[1]), row[2], (row[1]:gsub("\n", " | "))) end end

T.test("what publishers write into their books", function()
    each{ { "FICTION / Mystery & Detective / Police Procedural", "crime" }, { "Fiction\nThrillers\nSuspense\nGeneral", "crime" }, { "FICTION / Science Fiction / Space Opera", "space" },
        { "Fiction, Fantasy, Epic", "magic" }, { "FICTION / Horror", "horror" }, { "FICTION / Romance / Contemporary", "love" }, { "FICTION / Action & Adventure", "adventure" },
        { "FICTION / Historical / General", "history" }, { "HISTORY / Europe / Medieval", "history" }, { "HISTORY / Wars & Conflicts / World War II / General", "war" }, { "TRAVEL / Essays & Travelogues", "travel" },
        { "FICTION / Westerns", "western" }, { "JUVENILE FICTION / Animals / Bears", "children" }, { "HUMOR / Form / Essays", "humour" }, { "POETRY / American / General", "poetry" }, { "MUSIC / Genres & Styles / Jazz", "poetry" },
        { "BIOGRAPHY & AUTOBIOGRAPHY / Personal Memoirs", "lives" }, { "ART / History / General", "art" }, { "NATURE / Animals / Birds", "nature" }, { "SCIENCE / Physics / Quantum Theory", "science" },
        { "COMPUTERS / Programming / Games", "technology" }, { "TECHNOLOGY & ENGINEERING / Electrical", "technology" }, { "PHILOSOPHY / Movements / Existentialism", "thought" }, { "RELIGION / Buddhism / Zen", "thought" },
        { "POLITICAL SCIENCE / Political Ideologies / Democracy", "society" }, { "SOCIAL SCIENCE / Sociology / General", "society" }, { "BUSINESS & ECONOMICS / Finance", "society" }, { "LAW / Constitutional", "society" } }
end)

T.test("the subject headings of libraries, which the books of Project Gutenberg have", function()
    each{ { "Holmes, Sherlock (Fictitious character) -- Fiction\nDetective and mystery stories, English", "crime" }, { "Vampires -- Fiction\nHorror tales", "horror" }, { "Voyages, Imaginary -- Fiction\nShipwreck survival -- Fiction", "adventure" },
        { "Napoleonic Wars, 1800-1815 -- Campaigns -- Russia -- Fiction", "war" }, { "Frontier and pioneer life -- Fiction", "western" }, { "Courtship -- Fiction\nEngland -- Fiction", "love" }, { "Fairy tales", "magic" },
        { "Natural history", "nature" }, { "Time travel -- Fiction\nScience fiction", "space" }, { "Voyages and travels", "travel" }, { "Ethics\nStoics", "thought" }, { "English drama\nTragedies", "poetry" } }
end)

T.test("the codes of FB2 books, below the year that KOReader puts there, whatever the language", function()
    each{ { "2004\nsf_space\nsf_action", "space" }, { "det_classic", "crime" }, { "1998\nthriller", "crime" }, { "sf_fantasy", "magic" }, { "sf_horror", "horror" }, { "love_contemporary", "love" }, { "adv_maritime", "adventure" },
        { "adv_western", "western" }, { "child_prose", "children" }, { "prose_history", "history" }, { "prose_military", "war" }, { "humor_prose", "humour" }, { "nonf_biography", "lives" }, { "comp_programming", "technology" },
        { "sci_philosophy", "thought" }, { "sci_politics", "society" }, { "sci_phys", "science" }, { "antique_myths", "magic" }, { "dramaturgy", "poetry" }, { "2004\nprose_contemporary", nil }, { "2004", nil } }
end)

T.test("German, French, Spanish and Italian", function()
    each{ { "Krimi", "crime" }, { "Liebesromane", "love" }, { "Historischer Roman", "history" }, { "Geschichte", "history" }, { "Kinderbuch", "children" }, { "Reiseberichte", "travel" }, { "Lyrik", "poetry" }, { "Philosophie", "thought" }, { "Bildende Künste", "art" }, { "Märchen", "magic" },
        { "Romans policiers", "crime" }, { "Poésie", "poetry" }, { "POÉSIE", "poetry" }, { "Guerre mondiale (1914-1918)", "war" }, { "Récits de voyage", "travel" }, { "Jeunesse", "children" }, { "Histoire", "history" }, { "Science-fiction", "space" },
        { "Novela\nPoliciaco", "crime" }, { "Ciencia ficción", "space" }, { "Fantástico", "magic" }, { "Bélico", "war" }, { "Histórico", "history" }, { "Biografía", "lives" }, { "Ciencia", "science" },
        { "Gialli", "crime" }, { "Fantascienza", "space" }, { "Avventura", "adventure" }, { "Filosofia", "thought" }, { "Umorismo", "humour" } }
end)

T.test("no symbol is better than a guessed one", function()
    each{ { "", nil }, { "Fiction", nil }, { "Fiction\nGeneral\nLiterary", nil }, { "Domestic fiction\nEngland -- Fiction", nil }, { "calibre\nto read\n2019", nil }, { "COOKING / Regional & Ethnic / Italian", nil } }
    T.equal(Kinds.of(nil), nil, "no keywords at all")
end)

T.test("words are read as a whole", function()
    each{ { "Warsaw (Poland)", nil }, { "Arthritis", nil }, { "Lawrence, D. H.", nil }, { "Lovecraft, H. P.", nil }, { "Spyri, Johanna", nil }, { "Star Wars", "space" }, { "Civilization, Western", "history" }, { "Western", "western" },
        { "English literature -- History and criticism", nil }, { "Computer science", "technology" }, { "Magic realism (Literature)", nil }, { "Architecture, Gothic", "art" },
        { "Romanticism -- Great Britain", nil }, { "Information retrieval", nil }, { "Imaginary wars and battles -- Fiction\nMartians -- Fiction", "space" }, { "Great Britain -- Antiquities, Roman", "history" }, { "Paranormal fiction, American", "horror" } }
end)

T.test("most of the tags decide, and among equals the one that the book names first", function()
    each{ { "Horror\nDetective stories\nMurder", "crime" }, { "Humor\nAdventure stories\nSea stories", "adventure" }, { "Love\nWar", "love" }, { "War\nLove", "war" } }
end)

T.test("a novel about scholars or judges is none of their books", function()
    each{ { "Social classes -- Fiction\nEngland -- Social life and customs -- Fiction", nil }, { "Autobiographical fiction", nil }, { "Clergy -- Fiction\nReligious fiction", nil }, { "Scientists -- Fiction\nPhysics", nil },
        { "Politicians -- Fiction\nLove stories", "love" }, { "Novel\nPhilosophy", nil }, { "Nonfiction\nBiography", "lives" }, { "Non-Fiction\nPhilosophy", "thought" } }
end)

T.test("who a book is for is only told when nothing tells what it is", function()
    each{ { "Young Adult\nJuvenile Fiction\nFantasy", "magic" }, { "Conduct of life -- Juvenile fiction\nCousins -- Juvenile fiction\nAdventure stories", "adventure" }, { "Rabbits -- Juvenile fiction\nChildren's stories", "children" }, { "Young Adult", "children" } }
end)

T.test("a PDF has all its keywords in one line", function()
    each{ { "crime, London, murder, war", "crime" }, { "physics; quantum mechanics; war", "science" }, { "Voyages, Imaginary", "adventure" } }
end)

T.test("every kind has a name, and Kinds.of gives no other", function()
    local names = 0
    for _ in pairs(Kinds.names) do names = names + 1 end
    T.equal(names, 20)
end)
