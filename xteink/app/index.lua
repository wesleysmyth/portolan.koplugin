-- Portolan for Licorice, the system of the Xteink X4 Pro and X4 Classic. It hands the books and days that the reader has counted to the web page, which draws them as a sea chart.
-- The app only says what the reader knows. What that means is decided in licorice.js on the page, because a page can be mended for everybody and an installed app can't.
local PAGE, FOLDER, FILE = "https://wesleysmyth.github.io/portolan.koplugin/#licorice=", "Public", "Portolan.html"
local WORTH_A_BOOK, WORTH_A_DAY = 600, 60 -- seconds, as on the page
local ROOM = 857 -- bytes. A longer text needs so many squares that fewer than four dots are left for each, too small for some phones
local SLICE = 250 -- ms. The system closes an app that doesn't answer for a second
local OLDEST = "2020-01" -- there was no such reader before
local WAY = "connect the reader to a computer and open " .. FILE .. " in the folder " .. FOLDER .. "."
local GAPS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local HTML = [[
<!DOCTYPE html>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>Portolan</title>
<meta http-equiv="refresh" content="0; url=%s">
<p><a href="%s">Draw the books of this reader as a sea chart</a></p>
]]

local years, at = {}, 0 -- { name, books, seconds }, the oldest first, and the one on the screen
local news = "Reading your books ..." -- fills the screen as long as there is no year
local trouble -- why there is no file
local code -- the picture for years[at]
local began -- when the reader last gave the app some time

-- ---- what the reader knows ----
local function rest() if ctx.clock:millis() - began > SLICE then coroutine.yield() end end

local function number(date) -- counts the days, right from 1901 to 2099
    local y, m, d = date:match("^(%d+)-(%d+)-(%d+)")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 3 then y, m = y - 1, m + 12 end
    return 365 * y + y // 4 + (153 * (m - 3) + 2) // 5 + d
end

local function words(v) return type(v) == "string" and v or "" end -- one odd entry must not cost the others
local function amount(v) return type(v) == "number" and v or 0 end
local function long(y, m) return m == 2 and (y % 4 == 0 and 29 or 28) or 30 + (m + m // 8) % 2 end -- days of a month
local function day(v) -- any other one comes from a wrong clock
    local y, m, d = words(v):match("^(20[2-9]%d)%-(%d%d)%-(%d%d)")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    return y and m >= 1 and m <= 12 and d >= 1 and d <= long(y, m) and v:sub(1, 10) or ""
end

local function look_up() -- returns the books in the order of the reader
    local books, by_id, first, last = {}, {}, "9999-12", ""
    for _, b in ipairs(ctx.reader:all_books()) do
        if amount(b.sec) >= WORTH_A_BOOK then
            local book, from, to = { title = words(b.title), author = "", finished = b.finished, sec = b.sec, days = {}, ends = {} }, day(b.first_date), day(b.last_date)
            books[#books + 1] = book
            if b.id then by_id[b.id] = book end
            for _, date in ipairs({ from, to }) do if date ~= "" then book.ends[#book.ends + 1] = date end end
            if from < first then first = from end
            if to > last then last = to end
        end
    end
    if first < OLDEST then first = OLDEST end
    rest()
    for _, b in ipairs(ctx.reader:books()) do -- knows the author and the real title. all_books only has the name of the file, but nothing is missing there
        local book = by_id[b.id]
        if book then
            book.percent = tonumber(b.percent)
            if words(b.title) ~= "" then book.title, book.author = b.title, words(b.author) end
        end
    end
    local y, m = tonumber(first:sub(1, 4)), tonumber(first:sub(6, 7))
    while ("%04d-%02d"):format(y, m) <= last do -- one month at a time, a year of days would fill the memory
        rest()
        local month = ("%04d-%02d-"):format(y, m)
        for _, d in ipairs(ctx.reader:book_days(month .. "01", month .. long(y, m))) do
            local book = by_id[d.id]
            if book and amount(d.sec) >= WORTH_A_DAY and day(d.date) ~= "" then book.days[#book.days + 1] = day(d.date) end
        end
        y, m = y + m // 12, m % 12 + 1
    end
    return books
end

-- ---- what the page gets: /The+Lamp~Ada+Keeper~f~121~251231AB, see licorice.js ----
local function plain(name) return (name:gsub("[^A-Za-z0-9_., -]", function(c) return ("%%%02X"):format(c:byte()) end):gsub(" ", "+")) end

local function short(title, author) -- the chart has no room for a subtitle either
    local name, by
    if author == "" then name, by = title:match("^(.+)( %- .+)$") end -- the name of a file, see licorice.js. It has _ in place of a colon
    return ((name or title):gsub("(.)[:_] .*", "%1"):gsub("(.) %(.*", "%1")) .. (by or "")
end

local function dates(days) -- nothing if there is none. Otherwise the first one, and a letter for each next one: A is the day after. A dash stands for 52 days
    if not days[1] then return "" end
    table.sort(days)
    local text, before = { (days[1]:gsub("%D", ""):sub(3)) }, number(days[1])
    for i = 2, #days do
        local gap = number(days[i]) - before - 1
        if gap >= 0 then text[#text + 1] = ("-"):rep(gap // #GAPS) .. GAPS:sub(gap % #GAPS + 1, gap % #GAPS + 1) end
        before = before + gap + 1
    end
    return table.concat(text)
end

local function link(books, name) -- name: how to write a title
    local text = { PAGE }
    for _, b in ipairs(books) do text[#text + 1] = ("/%s~%s~%s~%d~%s"):format(plain(name(b.title, b.author)), plain(b.author), b.finished and "f" or b.percent or "", b.sec // 60, b.dates) end
    return table.concat(text)
end

local function as_it_is(title) return title end

local function save(books) -- returns what went wrong
    local folder = ctx.files:folder(FOLDER)
    if folder:exists(FILE) and not (folder:read(FILE, 0, 4096) or ""):find("url=" .. PAGE, 1, true) then return "There is another " .. FILE .. " in the folder " .. FOLDER .. ". Rename it, then open this app again." end
    local all = link(books, as_it_is)
    assert(folder:write(FILE, HTML:format(all, all)))
end

local function gather()
    local by_name, all, now = {}, {}, ctx.clock:now()
    local today = now.valid and ("%d-%02d-%02d"):format(now.year, now.month, now.day) or "9999"
    for _, book in ipairs(look_up()) do
        rest()
        if book.title ~= "" then
            local days = #book.days > 0 and book.days or book.ends
            book.dates, all[#all + 1] = dates(days), book
            if days[1] then
                local last = #days
                while last > 1 and days[last] > today do last = last - 1 end -- the page doesn't believe days in the future either
                local name = days[last]:sub(1, 4) -- a book belongs to the year in which it was read last
                local year = by_name[name]
                if not year then year = { name = name, books = {}, seconds = 0 }; by_name[name] = year; years[#years + 1] = year end
                year.books[#year.books + 1], year.seconds = book, year.seconds + book.sec
            end
        end
    end
    if #all == 0 then news = "No book was open for ten minutes yet. Read a little, then come back."; return end
    table.sort(years, function(a, b) return a.name < b.name end)
    at = #years
    for i, year in ipairs(years) do if #year.books >= 3 then at = i end end -- in January most people still look back
    rest()
    local fine, what = pcall(save, all)
    trouble = fine and what or not fine and "The reader couldn't save the file for a computer. Is the card full?" or nil
    if at == 0 then news = trouble or "This reader doesn't know on which days you read. To choose the year yourself, " .. WAY end
end

-- ---- the screen ----
local function encode() -- the code for this year, if there is one that a phone can read
    if code and code.release then code:release() end
    code = nil
    for _, name in ipairs({ as_it_is, short }) do
        local text = link(years[at].books, name)
        if #text <= ROOM then code = ctx.qr:encode(text); return end
    end
end

local function turn(step)
    if not years[at + step] then return end
    at = at + step
    encode()
    ctx:invalidate()
end

local job = coroutine.create(gather)
local function go_on()
    began = ctx.clock:millis()
    local fine = coroutine.resume(job)
    if fine and coroutine.status(job) == "suspended" then ctx:after(1, go_on); return end
    if not fine then years, news = {}, "Portolan can't read the statistics of this reader." end
    if years[at] then encode() end
    ctx:invalidate()
end

function on_load() ctx:after(30, go_on) end

function on_draw(_, g)
    local function say(y, h, text, font) g:text_box(24, y, 432, h, text, { font = ctx.fonts[font], align = "center" }) end
    g:clear(0)
    say(14, 44, "Portolan", "large")
    local year = years[at]
    if not year then say(300, 200, news, "medium"); return end
    local hours = year.seconds // 3600
    say(62, 34, ("%s  %s: %d %s, %d %s  %s"):format(years[at - 1] and "<" or "", year.name, #year.books, #year.books == 1 and "book" or "books", hours, hours == 1 and "hour" or "hours", years[at + 1] and ">" or ""), "medium")
    if code then
        local size = code.width * (468 // code.width)
        g:image(code, (480 - size) // 2, 104 + (468 - size) // 2, { w = size, h = size, invert = ctx.device:display().dark }) -- stays black on white in dark mode, not every phone reads it the other way round
        say(586, 56, "Scan this with your phone, and every book becomes an island on a sea chart.", "small")
        say(652, 84, trouble or "For the sleep screen " .. WAY, "small")
    else
        say(250, 200, #year.books .. " books are too many for a code that a phone can read. " .. (trouble or "Instead " .. WAY), "medium")
    end
    say(742, 50, "Your list is only in the code and the file. Nothing is uploaded.", "small")
end

function on_input(_, event)
    if event.type == "pointer" and event.phase == "up" then
        if event.gesture == "swipe_left" then turn(1) elseif event.gesture == "swipe_right" then turn(-1)
        elseif event.y < 104 then turn(event.x < 240 and -1 or 1) end
    elseif event.type == "key" and event.phase == "down" then
        if event.key == "left" or event.key == "up" then turn(-1) elseif event.key == "right" or event.key == "down" then turn(1) end
    end
    return event.key ~= "back"
end

function on_leave() if code and code.release then code:release() end end
