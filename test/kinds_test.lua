local T = ...
local Kinds = require("portolan/kinds")

-- Keywords as KOReader has them: one in each line. Every line of a list here is a book of its own, and a failure names all the wrong ones.
local function each(list)
    local wrong = {}
    for _, row in ipairs(list) do
        local got = Kinds.of(row[1])
        if got ~= row[2] then wrong[#wrong + 1] = ("%s: got %s, want %s"):format(row[1]:gsub("\n", " | "), tostring(got), tostring(row[2])) end
    end
    T.ok(#wrong == 0, "wrong kinds\n        " .. table.concat(wrong, "\n        "))
end

T.test("what publishers write into their books", function()
    each{ { "FICTION / Mystery & Detective / Police Procedural", "crime" }, { "Fiction\nThrillers\nSuspense\nGeneral", "crime" }, { "FICTION / Science Fiction / Space Opera", "space" },
        { "Fiction, Fantasy, Epic", "magic" }, { "FICTION / Horror", "horror" }, { "FICTION / Romance / Contemporary", "love" }, { "FICTION / Action & Adventure", "adventure" },
        { "FICTION / Historical / General", "history" }, { "HISTORY / Europe / Medieval", "history" }, { "HISTORY / Wars & Conflicts / World War II / General", "war" }, { "TRAVEL / Essays & Travelogues", "travel" },
        { "FICTION / Westerns", "western" }, { "JUVENILE FICTION / Animals / Bears", "children" }, { "HUMOR / Form / Essays", "humour" }, { "POETRY / American / General", "poetry" }, { "MUSIC / Genres & Styles / Jazz", "poetry" },
        { "BIOGRAPHY & AUTOBIOGRAPHY / Personal Memoirs", "lives" }, { "ART / History / General", "art" }, { "NATURE / Animals / Birds", "nature" }, { "SCIENCE / Physics / Quantum Theory", "science" },
        { "COMPUTERS / Programming / Games", "technology" }, { "TECHNOLOGY & ENGINEERING / Electrical", "technology" }, { "PHILOSOPHY / Movements / Existentialism", "thought" }, { "RELIGION / Buddhism / Zen", "thought" },
        { "POLITICAL SCIENCE / Political Ideologies / Democracy", "society" }, { "SOCIAL SCIENCE / Sociology / General", "society" }, { "BUSINESS & ECONOMICS / Finance", "society" }, { "LAW / Constitutional", "society" } }
end)

T.test("more headings of publishers, with the kind above each group", function()
    local list = {}
    local function group(kind, headings) for heading in headings:gmatch("[^\n]+") do list[#list + 1] = { heading:match("^%s*(.-)%s*$"), kind } end end
    group("crime", [[FICTION / Thrillers / Espionage
        FICTION / Thrillers / Military
        FICTION / Mystery & Detective / Historical
        FICTION / Mystery & Detective / Cozy / Cats & Dogs
        FICTION / Crime
        TRUE CRIME / Murder / Serial Killers]])
    group("space", [[FICTION / Science Fiction / Alien Contact
        FICTION / Science Fiction / Military
        FICTION / Science Fiction / Space Exploration
        FICTION / Dystopian
        FICTION / Alternative History
        YOUNG ADULT FICTION / Science Fiction / Time Travel]])
    group("magic", [[FICTION / Fantasy / Dragons & Mythical Creatures
        FICTION / Fairy Tales, Folk Tales, Legends & Mythology
        JUVENILE FICTION / Fantasy & Magic]])
    group("horror", [[FICTION / Ghost
        FICTION / Gothic
        FICTION / Occult & Supernatural]])
    group("love", [[FICTION / Romance / Historical / Regency
        FICTION / Romance / Paranormal / Vampires
        FICTION / Romance / Western
        YOUNG ADULT FICTION / Romance / Contemporary]])
    group("adventure", [[FICTION / Sea Stories
        JUVENILE FICTION / Action & Adventure / Pirates]])
    group("history", [[HISTORY / Ancient / Rome
        HISTORY / United States / 20th Century
        HISTORY / Modern / 19th Century
        HISTORY / Women]])
    group("war", [[HISTORY / Wars & Conflicts / World War I
        HISTORY / Military / Naval
        HISTORY / United States / Civil War Period (1850-1877)
        FICTION / War & Military
        POLITICAL SCIENCE / Genocide & War Crimes]])
    group("travel", [[TRAVEL / Special Interest / Hikes & Walks
        TRAVEL / Europe / Italy]])
    group("humour", [[HUMOR / Topic / Politics
        FICTION / Satire
        FICTION / Humorous / Black Humor]])
    group("poetry", [[DRAMA / Shakespeare
        PERFORMING ARTS / Theater / History & Criticism
        MUSIC / Individual Composer & Musician]])
    group("lives", [[BIOGRAPHY & AUTOBIOGRAPHY / Adventurers & Explorers
        BIOGRAPHY & AUTOBIOGRAPHY / Science & Technology
        BIOGRAPHY & AUTOBIOGRAPHY / Military
        BIOGRAPHY & AUTOBIOGRAPHY / Music]])
    group("art", [[PHOTOGRAPHY / Techniques / General
        ARCHITECTURE / Buildings / Residential
        DESIGN / Graphic Arts / Typography
        PERFORMING ARTS / Film / Direction & Production]])
    group("nature", [[GARDENING / Vegetables
        PETS / Dogs / General
        NATURE / Ecosystems & Habitats / Forests & Rainforests]])
    group("science", [[SCIENCE / Life Sciences / Evolution
        SCIENCE / Astronomy
        MATHEMATICS / Statistics
        MEDICAL / Neurology]])
    group("technology", [[COMPUTERS / Artificial Intelligence / General
        COMPUTERS / Software Development & Engineering / Project Management
        TECHNOLOGY & ENGINEERING / Robotics]])
    group("thought", [[PHILOSOPHY / Ethics & Moral Philosophy
        PSYCHOLOGY / Cognitive Psychology & Cognition
        SELF-HELP / Personal Growth / Success
        BODY, MIND & SPIRIT / Supernatural (incl. Ghosts)
        RELIGION / Christian Living / Spiritual Growth
        BIBLES / New International Version / General]])
    group("society", [[POLITICAL SCIENCE / Terrorism
        POLITICAL SCIENCE / Law Enforcement
        BUSINESS & ECONOMICS / Leadership
        LAW / Criminal Law / General
        SOCIAL SCIENCE / Criminology
        SOCIAL SCIENCE / Feminism & Feminist Theory
        SOCIAL SCIENCE / Popular Culture]])
    group("children", [[JUVENILE FICTION / Social Themes / Friendship
        JUVENILE NONFICTION / Concepts / Colors
        YOUNG ADULT FICTION / Coming of Age]])
    group(nil, [[FICTION / Literary
        FICTION / Family Life / Siblings
        FICTION / Medical
        FICTION / Legal
        FICTION / Christian / General
        FICTION / Biographical
        FICTION / Coming of Age
        FICTION / World Literature / Japan
        COMICS & GRAPHIC NOVELS / Superheroes
        LITERARY COLLECTIONS / Essays
        LITERARY CRITICISM / European / English, Irish, Scottish, Welsh
        COOKING / Courses & Dishes / Bread
        HEALTH & FITNESS / Diet & Nutrition / General
        SPORTS & RECREATION / Baseball / General
        CRAFTS & HOBBIES / Knitting
        FAMILY & RELATIONSHIPS / Children with Special Needs
        HOUSE & HOME / Do-It-Yourself / General
        FOREIGN LANGUAGE STUDY / French
        REFERENCE / Dictionaries]])
    each(list)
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
        { "Operating systems (Computers)", "technology" }, { "Operations research", nil }, { "Operas", "poetry" }, { "Crimea (Ukraine)", nil }, { "Crimean War, 1853-1856", "war" }, { "Chemins de fer", nil }, { "Dragonflies", nil },
        { "Congo (Democratic Republic)", nil }, { "Hindu Kush Mountains (Afghanistan and Pakistan)", nil }, { "Forest management", nil }, { "Reinforced concrete -- Design and construction", nil }, { "United States. Army. American Expeditionary Forces", "war" },
        { "Romanticism -- Great Britain", nil }, { "Information retrieval", nil }, { "Imaginary wars and battles -- Fiction\nMartians -- Fiction", "space" }, { "Great Britain -- Antiquities, Roman", "history" }, { "Paranormal fiction, American", "horror" } }
end)

T.test("what only sounds like another kind", function()
    each{ { "War on Terror, 2001-2009", "war" }, { "France -- History -- Reign of Terror, 1793-1794", "history" }, { "Terror", "horror" }, { "Cuentos de terror", "horror" }, { "Humour noir", "humour" }, { "Roman noir", "crime" }, { "FICTION / Noir", "crime" },
        { "Outer space -- Exploration", "science" }, { "SCIENCE / Space Science / Space Exploration", "science" }, { "Outer space -- Exploration -- Fiction", "space" }, { "Voyages dans le temps", "space" }, { "Alternative histories (Fiction)", "space" },
        { "War crimes", "war" }, { "HISTORY / Wars & Conflicts / World War II / Pacific Theater", "war" }, { "Ciencia militar", "war" }, { "Commedia dell'arte", "poetry" }, { "BIOGRAPHY & AUTOBIOGRAPHY / Criminals & Outlaws", "lives" }, { "BODY, MIND & SPIRIT / Witchcraft", "thought" },
        { "Love in literature", nil }, { "LITERARY CRITICISM / Science Fiction & Fantasy", nil }, { "LITERARY CRITICISM / Mystery & Detective", nil }, { "LANGUAGE ARTS & DISCIPLINES / Linguistics / General", nil }, { "SPORTS & RECREATION / Martial Arts / General", nil }, { "FICTION / Magical Realism", nil },
        { "Canada, Western -- Fiction", nil }, { "Fiction, Western", "western" }, { "Western -- Fiction", "western" }, { "Children -- Care and hygiene", nil }, { "Children’s stories", "children" }, { "Children", "children" } }
end)

T.test("what shops and readers write", function()
    each{ { "Electronic books", nil }, { "Electronics", "technology" }, { "Ciencias sociales", "society" }, { "Sciences sociales", "society" }, { "Scienze sociali", "society" }, { "Sozialwissenschaften", "society" }, { "Sciences humaines", "society" },
        { "Ciencias ocultas", "thought" }, { "Sciences occultes", "thought" }, { "Künstliche Intelligenz", "technology" }, { "Kunststoff", nil }, { "Kunst", "art" }, { "Kunstgeschichte", "art" }, { "Jugendstil", nil }, { "Jugendbuch", "children" },
        { "Guerrero (Mexico)", nil }, { "Guerras napoleónicas", "war" }, { "Human nature", nil }, { "Naturaleza humana", nil }, { "Love of nature", nil }, { "Amor propio", nil }, { "The Art of Happiness", nil }, { "Arte de vivir", nil }, { "Art of War", "war" },
        { "Battlestar Galactica", "space" }, { "Battles", "war" }, { "Culture wars", nil }, { "Tug of war", nil }, { "Trade war", "society" }, { "Wirtschaftskrimi", "crime" }, { "Psychothriller", "crime" } }
end)

T.test("the shelves that readers make for themselves", function()
    each{ { "love-it", nil }, { "books-i-love", nil }, { "love", "love" }, { "rom-com", "love" }, { "rom-coms", "love" }, { "nordic-noir", "crime" }, { "scandi-noir", "crime" }, { "historical-romance", "love" }, { "romantasy", "magic" }, { "fairytales", "magic" }, { "fae", "magic" }, { "sci-fi-fantasy", nil }, { "fantasy-sci-fi", nil }, { "sci-fi-and-fantasy", nil },
        { "Science Fiction and Fantasy", nil }, { "sci-fi-fantasy\nspace-opera", "space" }, { "wwii", "war" }, { "ww2-fiction", "war" }, { "WWI", "war" }, { "whodunit", "crime" }, { "cozy-mystery", "crime" }, { "true-crime", "crime" }, { "funny", "humour" }, { "kids", "children" },
        { "middle-grade", "children" }, { "ya", "children" }, { "ya-fantasy", "magic" }, { "ya leído", nil }, { "to-read\nfavorites\nowned\n2026-reads\nbook-club\nkindle\naudiobooks\nclassics\nliterary-fiction\nshort-stories\ngraphic-novels", nil },
        { "non-fiction\nhistory", "history" }, { "self-help", "thought" }, { "memoirs", "lives" }, { "historical-fiction", "history" } }
end)

-- Many shelves are about the reader: what they missed in a book, what they thought of it, and where they keep it.
T.test("a shelf that says what a book is not, or what somebody thought of it, tells no genre", function()
    each{ { "not-romance", nil }, { "no-romance", nil }, { "non-romance", nil }, { "anti-romance", nil }, { "zero-romance", nil }, { "hated-the-romance", nil }, { "romance-subplot", nil }, { "non-fantasy", nil }, { "no-fantasy", nil }, { "Not Sci-Fi", nil }, { "not-horror", nil },
        { "not-a-thriller", nil }, { "not-funny", nil }, { "did-not-love", nil }, { "didn-t-love", nil }, { "Didn’t love", nil }, { "no-love-for-this", nil }, { "love-to-reread", nil }, { "love-the-cover", nil }, { "self-love", nil }, { "love-hate", nil }, { "love-love-love", nil }, { "don-t-love", nil }, { "still-love", nil }, { "romance-free", nil }, { "without-romance", nil }, { "nature-vs-nurture", nil }, { "Nature and nurture", nil }, { "amor-towles", nil }, { "great-chemistry", nil }, { "no-chemistry", nil }, { "lyrical-prose", nil },
        { "not-romance\nhorror", "horror" }, { "Non-Western philosophy", "thought" }, { "Anti-communist movements", "society" }, { "No plays -- Translations into English", "poetry" }, { "slow-burn-romance", "love" }, { "no-spice-romance", "love" }, { "No. 1 Ladies' Detective Agency (Imaginary organization) -- Fiction", "crime" }, { "zero-gravity-sci-fi", "space" }, { "without-a-trace-mystery", "crime" }, { "No-fault divorce -- Law and legislation", "society" }, { "No (Japanese drama and theater)", "poetry" }, { "no-magic", nil }, { "no-horror", nil }, { "love-story", "love" }, { "chemistry", "science" }, { "Lyrical ballads", "poetry" } }
end)

T.test("a shelf that says where a book is, or when it was read, tells no genre", function()
    each{ { "on-my-computer", nil }, { "ebook-on-computer", nil }, { "electronic", nil }, { "own-electronic", nil }, { "comp-titles", nil }, { "comp-lit", nil }, { "battle-of-the-books", nil }, { "pirated", nil }, { "treasured", nil }, { "read-while-traveling", nil }, { "to-explore", nil }, { "exploring-new-genres", nil },
        { "Essays on computer science", "technology" }, { "computers", "technology" }, { "Electronic data processing", "technology" }, { "Britain, Battle of, Great Britain, 1940", "war" }, { "Battle of the Bulge", "war" }, { "pirates", "adventure" }, { "Piraten", "adventure" }, { "Buried treasure", "adventure" }, { "travel", "travel" }, { "Explorers", "travel" }, { "Exploración", "travel" }, { "Exploradores", "travel" } }
end)

T.test("the world of a series is no verse", function()
    each{ { "marvel-verse", nil }, { "the-grisha-verse", nil }, { "spider-verse", nil }, { "Verse", "poetry" }, { "Verse satire, English", "poetry" }, { "novels-in-verse", "poetry" }, { "Free verse", "poetry" }, { "College verse, English -- England -- Oxford", "poetry" }, { "child_verse", "poetry" }, { "Occasional verse -- Early works to 1800", "poetry" }, { "Society verse", "poetry" }, { "Blank verse", "poetry" }, { "Light verse", "poetry" }, { "Nonsense verses", "poetry" }, { "English verse", "poetry" }, { "Humorous verse", "poetry" }, { "Children's verse", "poetry" }, { "Love verse", "poetry" }, { "Cautionary tales and verse", "poetry" } }
end)

T.test("no fiction in Spanish, either", function()
    each{ { "No ficción\nFilosofía", "thought" }, { "No Ficción / Historia", "history" }, { "Ficción\nFilosofía", nil } }
end)

T.test("a dramatic novel is no play, and a novel about musicians no song", function()
    each{ { "Drama", "poetry" }, { "English drama -- Early modern", "poetry" }, { "Novela\nDrama", nil }, { "Narrativa\nDrama", nil }, { "Fiction\nFamily Saga\nDrama", nil }, { "Drama familiar", nil }, { "Family drama", nil }, { "Psychological Drama", nil },
        { "Theater -- Fiction", nil }, { "Musicians -- Fiction\nMusic -- Fiction", nil }, { "Shakespeare, William, 1564-1616\nDrama\nTragedies\nFiction", "poetry" },
        { "Fiction\nDrama\nPlays", "poetry" }, { "Operas -- Stories, plots, etc.", "poetry" }, { "Opera -- Fiction", nil } }
end)

T.test("the name of a person tells nothing", function()
    each{ { "Andersen, H. C. (Hans Christian), 1805-1875", nil }, { "Liebermann, Max", nil }, { "Church, Frederick Edwin, 1826-1900", nil }, { "Love, John, 1900-1970 -- Fiction", nil }, { "Garden, Mary, 1874-1967 -- Biography", "lives" },
        { "Shakespeare, William, 1564-1616 -- Tragedies", "poetry" }, { "World War, 1914-1918", "war" }, { "Stalingrad, Battle of, Volgograd, Russia, 1942-1943", "war" }, { "Indians of North America -- Wars, Western, 1866-1895", "war" },
        { "Punic War, 2nd, 218-201 B.C.", "war" }, { "First Coalition, War of the, 1792-1797", "war" }, { "Germany, history, 1933-1945", "history" }, { "Portola's Expedition, Calif., 1769-1770", "travel" }, { "Warren, Robert Penn, 1905-1989 -- Poetry", "poetry" } }
end)

T.test("most of the tags decide, and among equals the one that the book names first", function()
    each{ { "Horror\nDetective stories\nMurder", "crime" }, { "Humor\nAdventure stories\nSea stories", "adventure" }, { "Love\nWar", "love" }, { "War\nLove", "war" } }
end)

T.test("a novel about scholars or judges is none of their books", function()
    each{ { "Social classes -- Fiction\nEngland -- Social life and customs -- Fiction", nil }, { "Autobiographical fiction", nil }, { "Clergy -- Fiction\nReligious fiction", nil }, { "Scientists -- Fiction\nPhysics", nil },
        { "Politicians -- Fiction\nLove stories", "love" }, { "Novel\nPhilosophy", nil }, { "Narrativa\nReligión", nil }, { "Belletristik\nPolitik", nil }, { "Nonfiction\nBiography", "lives" }, { "Non-Fiction\nPhilosophy", "thought" } }
end)

T.test("who a book is for is only told when nothing tells what it is", function()
    each{ { "Young Adult\nJuvenile Fiction\nFantasy", "magic" }, { "Conduct of life -- Juvenile fiction\nCousins -- Juvenile fiction\nAdventure stories", "adventure" }, { "Rabbits -- Juvenile fiction\nChildren's stories", "children" }, { "Young Adult", "children" } }
end)

T.test("a PDF has all its keywords in one line", function()
    each{ { "crime, London, murder, war", "crime" }, { "physics; quantum mechanics; war", "science" }, { "Voyages, Imaginary", "adventure" }, { "crime, World War I, soldiers", "war" } }
end)

T.test("every kind has a name, and Kinds.of gives no other", function()
    local names = 0
    for _ in pairs(Kinds.names) do names = names + 1 end
    T.equal(names, 20)
end)
