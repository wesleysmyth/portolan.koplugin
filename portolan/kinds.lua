-- Finds out from a book's keywords what kind of book it is. They come from its publisher, from a library, or from whoever keeps it in calibre.
local Kinds = {}

Kinds.names = {
    crime = "Crime, thriller", space = "Science fiction", magic = "Fantasy", horror = "Horror", love = "Romance",
    adventure = "Adventure", history = "History", war = "War", travel = "Travel", western = "Western",
    children = "Children's book", humour = "Humour", poetry = "Poetry, drama, music", lives = "Lives, letters", art = "Art",
    nature = "Nature", science = "Science", technology = "Technology", thought = "Philosophy, faith", society = "Society, politics, law",
}

local SERIOUS = true -- in a novel such a keyword names what somebody in it does or believes, and doesn't count

-- Of one keyword the first row that finds something in it decides. Every entry is looked for at the beginning of a word: "histor" finds history and historical.
-- A space at its end stands for the end of the word, a | for the end of the keyword. One that begins with - is found inside of words, too: "Psychothriller". A row without a kind is for what sounds like something else.
-- History comes last, because everything has one: "Art / History" is about art.
-- The first rows are for headings that say themselves what a book is, whatever follows them, for shelves that tell more about the reader than about the book ("not-romance", "on-my-computer"), and for what goes to another kind in a novel.
-- The short ones like "det " are the codes of FB2 books. After the English words come German, French, Spanish and Italian ones, all without accents.
local ROWS = {
    { "poetry", "| no plays " }, -- the Japanese ones
    { nil, "history and criticism", "literary criticism", "in literature ", "science fiction fantasy", "science fiction and fantasy", "sci fi fantasy", "sci fi and fantasy", "fantasy sci", "fantasy and sci", "scifi fantasy", "fantasy scifi", "magic realism", "magical realism", "romance language", "language arts", "martial arts ", "juvenile delinquen", "electronic book", "love it ", "love this ", "i love ",
        "family drama", "drama familiar", "psychological drama", "culture war", "tug of war", "human nature", "naturaleza humana", "love of nature", "amor propio", "art of happiness", "art of living", "arte de vivir", "art de vivre",
        "| no ", "| not ", "| zero ", "| without ", "t love ", "| did not ", "| hated ", "| non romance", "| non fantasy", "| anti romance", "romance subplot", "romance free", "love to ", "love the ", "love love ", "love hate ", "still love ", "self love ", "amor towles", "great chemistry", "lyrical prose", "treasured ",
        "pirated ", "on my computer", "on computer |", "| electronic |", "own electronic", "comp title", "comp lit", "battle of the books", "nature vs", "nature and nurture", "while travel" },
    { "war", "wars conflicts", "war crimes " },
    { "society", SERIOUS, "trade war" },
    { "lives", SERIOUS, "| biography autobiography" },
    { "thought", SERIOUS, "body mind spirit" },
    { "science", SERIOUS, "outer space", "space science", "space explor", "space flight" },
    { "poetry", "poetry", "poem", "ballads ", "sonnet", "| verse ", "in verse ", "free verse ", "college verse ", "occasional verse ", "society verse ", "and verse ", "child verse ", "songs ", "plays ", "tragedies", "| operas ", "lyri", "gedicht", "poesi" },
    { "poetry", SERIOUS, "drama", "theater", "theatre", "music ", "| opera ", "operetta", "commedia ", "musik ", "teatro", "musique ", "musica " },
    { "love", "romance ", "love ", "courtship", "mate selection", "romantic ", "rom com ", "rom coms ", "romcom",
        "liebe ", "liebes", "amour ", "romantica ", "romantico ", "amor ", "amore " },
    { "western", "| western |", "westerns ", "western stories", "| western fiction", "fiction western", "adv western", "cowboy", "frontier and pioneer", "outlaws", "oeste " },
    { "horror", "horror", "ghost ", "ghosts ", "vampire", "werewol", "zombie", "monsters ", "haunted", "supernatural", "paranormal fiction", "occult fiction", "| gothic |", "gothic fiction", "gothic novel", "fiction gothic",
        "horreur", "| terror |", "de terror ", "ficcion terror ", "orrore " },
    { "magic", "fantasy", "fantasti", "magic ", "magical ", "dragon ", "dragons ", "dragones ", "fairy tale", "fairytale", "fae ", "romantasy", "fairies ", "wizard", "witch", "mytholog", "myths ", "folklore", "legends ", "arthurian", "arthur king", "elves ",
        "marchen", "contes ", "fantasia" },
    { "space", "science fiction", "sci fi ", "scifi ", "sf ", "space opera", "space warfare", "outer space", "space explor", "space flight", "alternative histor", "alternate histor", "imaginary wars", "star wars", "battlestar", "dystopia", "time travel", "cyberpunk", "steampunk", "interplanetary", "extraterrestrial", "life on other planets", "robots ",
        "ciencia ficcion", "fantascienza", "zeitreise", "voyages dans le temps", "viaje en el tiempo", "viajes en el tiempo", "viaje a traves del tiempo", "viajes interplanetarios" },
    { "crime", "crime ", "crimes ", "crimen ", "criminals ", "detective", "myster", "-thriller", "murder", "whodun", "private investigator", "serial killer", "espionage", "spies ", "spy ", "suspense", "police", "| noir ", "fiction noir ", "roman noir ", "romans noirs ", "nordic noir ", "scandi noir ", "det ",
        "krimi", "-krimi ", "policier", "espionnage", "policia", "intriga ", "novela negra", "giallo ", "gialli ", "polizies" },
    { "war", "war ", "wars ", "wwi ", "wwii ", "ww1 ", "ww2 ", "warfare", "militar", "expeditionary force", "soldier", "battle", "naval ", "krieg", "guerre ", "guerres ", "guerra ", "guerras ", "belic" },
    { "adventure", "adventure", "sea stories", "pirate", "treasure", "shipwreck", "castaway", "voyages imaginary", "adv ", "abenteuer", "aventur", "avventur" },
    { "travel", "travel", "voyage", "explorat", "explorac", "explorer", "expedition", "guidebook", "tourism", "reise", "viaje", "viaggi" },
    { "humour", "humor", "humour", "satire", "wit and", "jokes ", "funny ", "parod", "comedy ", "comedies ", "satira ", "umoris" },
    { "children", "children s ", "childrens ", "| children |", "| children fiction ", "fiction children ", "for children ", "| kids |", "kids books ", "middle grade ", "| ya |", "ya fiction ", "juvenil", "young adult", "picture book", "nursery", "child tale", "child prose", "child verse", "child adv", "kinder", "jugendbuch", "jugendliteratur", "jugendroman", "enfant", "jeunesse", "infantil", "bambini ", "ragazzi " },
    { "nature", "nature ", "natural history", "animals ", "birds ", "plants ", "garden", "botan", "zoolog", "ecolog", "trees ", "insects ", "dogs ", "cats ", "horses ", "wildlife",
        "natur ", "tiere ", "animaux ", "naturaleza ", "animales ", "natura ", "animali " },
    { "lives", SERIOUS, "biograph", "autobiograph", "memoir", "diaries ", "correspondence ", "biograf", "autobiograf", "memorias " },
    { "technology", SERIOUS, "technolog", "engineer", "computer", "comp ", "programming", "software", "machinery", "electri", "electro", "elektr", "internet ", "artificial intelligence", "aeronautic", "inventions ",
        "technik", "kunstliche intelligenz", "informatik", "informatiq", "informatic", "tecnolog", "tecnic" },
    { "thought", SERIOUS, "philosoph", "psycholog", "religio", "theolog", "ethics ", "spiritual", "christian", "bible", "buddh", "islam", "judaism", "hinduis", "hindus ", "church ", "sermons ", "self help", "self improvement",
        "conduct of life", "meditation", "mysticism", "stoic", "filosof", "psicolog", "ciencias ocultas", "sciences occultes", "scienze occulte" },
    { "society", SERIOUS, "politic", "econom", "business", "law ", "government", "sociolog", "social science", "social problems", "social conditions", "socialis", "communis", "feminis", "democracy", "democratie ", "democracia", "democrazia", "demokrati", "democratic party", "finance", "| management ", "personnel management", "industrial management", "time management",
        "anthropolog", "current affairs", "politik", "politiq", "wirtschaft", "sozialwissenschaft", "ciencias sociales", "sciences sociales", "sciences humaines", "scienze sociali", "recht ", "droit ", "derecho ", "diritto " },
    { "science", SERIOUS, "science ", "sciences ", "physics ", "sci phys ", "chemis", "chemic", "chemie ", "mathemati", "sci math ", "astronom", "biolog", "medicine ", "medical", "geolog", "evolution", "anatomy ", "physiolog", "quantum", "genetic",
        "wissenschaft", "naturwissenschaft", "medizin", "physik ", "physique ", "chimi", "medecine ", "ciencia", "fisica ", "quimica ", "matemati", "medicina ", "scienz" },
    { "art", SERIOUS, "art ", "arts ", "painting", "painters ", "architect", "photograph", "| design ", "graphic design", "interior design", "fashion design", "sculpt", "cinema", "motion picture", "kunst ", "kunste ", "kunstgeschichte", "kunstler ", "architekt", "fotogra", "peinture", "arte ", "pintura" },
    { "history", "histor", "antiquities", "archaeolog", "civilization ", "geschichte ", "histoire ", "storia ", "storico ", "storici " },
}

local FICTION = { "fiction ", "stories ", "tales ", "novel", "prose ", "narrativa ", "belletristik ", "| roman |", "romane ", "ficcion ", "romanzo ", "romanzi " }

local WITHOUT_ACCENTS = "aaaaaaaceeeeiiiidnooooo ouuuuyts" .. "aaaaaaaceeeeiiiidnooooo ouuuuyty" -- for the letters from À to ÿ

-- "| small letters without accents or signs |"
local function plain(text)
    text = text:gsub("\226\128[\128-\191]", " ") -- dashes and curved quotation marks
    text = text:gsub("\195([\128-\191])", function(letter) local at = letter:byte() - 127; return WITHOUT_ACCENTS:sub(at, at) end)
    text = "| " .. text:lower():gsub("[^%w\128-\255]+", " ") .. " |"
    return (text:gsub(" +", " "):gsub(" non fiction ", " nonfiction "):gsub(" no ficcion ", " nonfiction "))
end

-- Libraries write people as "Andersen, H. C. (Hans Christian), 1805-1875 -- Travel", and what somebody is called tells nothing about the book.
-- Some events look much the same: "Stalingrad, Battle of, Volgograd, Russia, 1942-1943".
local function without_person(tag)
    local name, rest = tag:match("^([^,]+, [%u\195].-), %d*%??(%-.*)$")
    if not name or name:find("--", 1, true) then return tag end
    for _, event in ipairs{ "War", "Battle", "Expedition" } do if name:find("%f[%w]" .. event .. "%f[%W]") then return tag end end
    return rest
end

local function finds(tag, words, from)
    for i = from, #words do
        local word, first = words[i], words[i]:sub(1, 1)
        if tag:find(first == "|" and word or first == "-" and word:sub(2) or " " .. word, 1, true) then return true end
    end
    return false
end

local function kind_of(tag, is_fiction)
    for _, row in ipairs(ROWS) do
        local serious = row[2] == SERIOUS
        if not (serious and is_fiction) and finds(tag, row, serious and 3 or 2) then return row[1] end
    end
end

-- One vote for each keyword. Among equals the one named first wins: publishers and libraries begin with what matters most.
-- That a book is for children only counts if nothing else is known, because it doesn't tell what kind of book it is.
-- Returns nothing if no keyword tells: no symbol is better than a guessed one.
function Kinds.of(keywords)
    local tags = {}
    for tag in (keywords or ""):gmatch("[^\n;]+") do tags[#tags + 1] = without_person(tag) end
    if #tags == 1 and tags[1]:find(",.*,") then -- a PDF has them all in one line
        local line = table.remove(tags)
        for tag in line:gmatch("[^,]+") do tags[#tags + 1] = tag end
    end
    local is_fiction = false
    for i, tag in ipairs(tags) do
        tags[i] = plain(tag)
        is_fiction = is_fiction or finds(tags[i], FICTION, 1)
    end
    local votes, order, best = {}, {}, nil
    for _, tag in ipairs(tags) do
        local kind = kind_of(tag, is_fiction)
        if kind then
            if not votes[kind] then votes[kind], order[#order + 1] = 0, kind end
            votes[kind] = votes[kind] + 1
        end
    end
    votes.children = votes.children and 0
    for _, kind in ipairs(order) do if not best or votes[kind] > votes[best] then best = kind end end
    return best
end

return Kinds
