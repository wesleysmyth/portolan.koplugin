-- Makes an untidy book title short enough for a map: at most two lines, each within the given room.
local Title = {}

-- A long dash is several bytes, and a Lua pattern sees bytes: turn it into a hyphen before any [...] meets it.
local function hyphens(text) return (text:gsub("–", "-"):gsub("—", "-")) end

local function trim(text) return (text:gsub("%s+", " "):gsub("^[%s%-:,;]+", ""):gsub("[%s%-:,;]+$", "")) end

local function plain(text) return trim(text:lower():gsub("[%p%s]+", " ")) end

-- Cuts "Title - Author" and "Author - Title".
local function without_author(title, author)
    if not author or plain(author) == "" then return title end
    local first, rest = title:match("^(.-)%s+%-%s+(.+)$")
    if first and plain(first) == plain(author) then return rest end
    local head, last = title:match("^(.+)%s+%-%s+(.-)$")
    if last and plain(last) == plain(author) then return head end
    return title
end

function Title.tidy(title, author)
    local text = trim(hyphens(title or ""):gsub("_", " "))
    text = trim(without_author(text, author and author:gsub("_", " ")))
    local bare = trim(text:gsub("%b()", " "):gsub("%b[]", " "):gsub("%b{}", " "))
    if bare ~= "" then text = trim(without_author(bare, author)) end
    return text ~= "" and text or "Untitled"
end

-- Every way to cut the text in two: at its spaces, or between characters if it has none.
local function cuts(text)
    local list = {}
    if text:find(" ", 1, true) then
        for at in text:gmatch("() ") do list[#list + 1] = { text:sub(1, at - 1), text:sub(at + 1) } end
    else
        for at in text:gmatch("()[^\128-\191][\128-\191]*") do
            if at > 1 then list[#list + 1] = { text:sub(1, at - 1), text:sub(at) } end
        end
    end
    return list
end

-- One line if it fits, else the two most even ones, else nothing.
local function wrap(text, measure, room)
    if measure(text) <= room then return { text } end
    local best, width
    for _, pair in ipairs(cuts(text)) do
        local wide = math.max(measure(pair[1]), measure(pair[2]))
        if wide <= room and (not width or wide < width) then best, width = pair, wide end
    end
    return best
end

local function dots(text, measure, room)
    while text ~= "" and measure(text .. "…") > room do
        local whole_words = text:match("^(.*%S)%s+%S+$")
        text = trim(whole_words or text:gsub("[^\128-\191][\128-\191]*$", ""))
    end
    return text .. "…"
end

-- The first line takes as many whole words as it can hold, the second ends in dots.
local function cut_short(text, measure, room)
    local first, rest
    for _, pair in ipairs(cuts(text)) do
        if measure(pair[1]) <= room then first, rest = pair[1], pair[2] end
    end
    if not first then return { dots(text, measure, room) } end
    return { first, dots(rest, measure, room) }
end

function Title.fit(title, author, measure, room)
    local text = Title.tidy(title, author)
    local lines = wrap(text, measure, room)
    if lines then return lines end
    local main = trim(text:match("^(.-)[:;]%s") or "")
    if main ~= "" then text = main end
    return wrap(text, measure, room) or cut_short(text, measure, room)
end

return Title
