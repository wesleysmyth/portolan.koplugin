-- Plays through Portolan like a user and writes down what it saw. Started by test/koreader/run.sh.
local OUT = os.getenv("DRIVE_OUT")
if not OUT then return { disabled = true } end

local DataStorage = require("datastorage")
local Device = require("device")
local Event = require("ui/event")
local SQ3 = require("lua-ljsqlite3/init")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local time = require("ui/time")

local Drive = WidgetContainer:extend{ name = "drive", is_doc_only = false }

local passed, failed = 0, 0
local function write(line) local f = io.open(OUT .. "/result.txt", "a"); f:write(line, "\n"); f:close() end
local function check(ok, what, note)
    if ok then passed = passed + 1 else failed = failed + 1 end
    write((ok and "ok    " or "FAIL  ") .. what .. (note and " (" .. note .. ")" or ""))
end

local function ui() return require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance end
-- The file of the open book. While a book opens there is neither a file browser nor a reader for a moment.
local function open_book() local r = require("apps/reader/readerui").instance; return r and r.document and r.document.file end
local function top() return UIManager:getTopmostVisibleWidget() or {} end
local function wait(seconds) coroutine.yield(seconds) end
local function wait_until(true_now, most) for _ = 1, (most or 8) * 10 do if true_now() then break end; wait(0.1) end; wait(0.2) end
local function no_message() local w = top(); return not w.text and not w.timeout end
local function picture(name) os.execute(("import -window root '%s/pictures/%s.png'"):format(OUT, name)) end
local function click(x, y) os.execute(("xdotool mousemove %d %d click 1"):format(x, y)); wait(0.6) end
local function hold(x, y) os.execute(("xdotool mousemove %d %d mousedown 1"):format(x, y)); wait(1.2); os.execute("xdotool mouseup 1"); wait(0.6) end
local function key(name) os.execute("xdotool key " .. name); wait(0.8) end
local function read(file) local f = io.open(file, "rb"); if not f then return end; local all = f:read("*a"); f:close(); return all end
local function show() ui():handleEvent(Event:new("ShowPortolan")); wait(0.4) end

-- How many points differ between two pictures, and the first row in which one does.
local function differing(a, b)
    local points, first = 0
    for y = 0, a:getHeight() - 1 do for x = 0, a:getWidth() - 1 do
        if a:getPixel(x, y):getColor8().a ~= b:getPixel(x, y):getColor8().a then points, first = points + 1, first or y end
    end end
    return points, first
end
local function load_picture(file) return require("ui/renderimage"):renderImageFile(file, false) end

local function find_button(dialog, text)
    for _, row in ipairs(dialog and dialog.buttons or {}) do for _, b in ipairs(row) do if b.text and b.text:find(text, 1, true) then return b end end end
end

local function write_book(name, title, first, last, genre)
    local f = io.open(("%s/books/%s.fb2"):format(OUT, name), "w")
    f:write(('<?xml version="1.0" encoding="UTF-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info>%s<author><first-name>%s</first-name><last-name>%s</last-name></author><book-title>%s</book-title><lang>en</lang></title-info></description><body><section>')
        :format(genre and "<genre>" .. genre .. "</genre>" or "", first, last, title))
    for i = 1, 400 do f:write(("<p>%s, paragraph %d. The sea was calm, the wind fair, and nobody on board could say where the voyage would end or whether it would.</p>"):format(title, i)) end
    f:write("</section></body></FictionBook>"); f:close()
    return ("%s/books/%s.fb2"):format(OUT, name)
end

local function database(use)
    local conn = SQ3.open(DataStorage:getSettingsDir() .. "/statistics.sqlite3")
    local result = use(conn)
    conn:close()
    return result
end

-- Adds a year of other books to the real database that KOReader has just made.
local function fill_statistics(year)
    local books, days = require("portolan/sample").tables(year)
    return database(function(conn)
        for _, b in ipairs(books) do
            conn:exec(("INSERT INTO book (id, title, authors, pages, total_read_pages, md5) VALUES (%d, '%s', '%s', %d, %d, '%s')")
                :format(b.id + 100, b.title, b.authors, b.pages, b.read_pages, b.md5))
        end
        for i, d in ipairs(days) do
            conn:exec(("INSERT INTO page_stat_data (id_book, page, start_time, duration, total_pages) VALUES (%d, %d, %d, %d, 500)"):format(d.id + 100, i, d.last, d.seconds))
        end
        return tonumber(conn:rowexec("SELECT COUNT(*) FROM page_stat_data"))
    end)
end

local function add_reading(id, page, when, seconds)
    database(function(conn) conn:exec(("INSERT INTO page_stat_data (id_book, page, start_time, duration, total_pages) VALUES (%d, %d, %d, %d, 500)"):format(id, page, when, seconds)) end)
end

-- Stories that don't need each other, so run.sh can play them at the same time.
local stories = {}

local function menu_items()
    local menu = ui().menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end -- as KOReader does when the menu is opened for the first time
    for _, tab in ipairs(menu.tab_item_table) do for _, item in ipairs(tab) do
        if item.text and item.text:find("Portolan", 1, true) then return item.sub_item_table end
    end end
end

local function menu_item(text)
    for _, item in ipairs(menu_items()) do if item.text == text then return item end end
end
local TOGETHER = "Keep an author's books together"
local ROUTE = "Draw the route from book to book"
local GENRE = "Draw a symbol for each book's genre"
local FLAG = "Put the flag on finished books"
local OFF = "Books taken off the chart"

local function menu_texts()
    local menu = ui().menu
    menu:onShowMenu()
    wait(0.5)
    local texts = {}
    for i, item in ipairs(menu_items()) do texts[i] = item.text end
    picture("menu")
    menu:onCloseFileManagerMenu()
    wait(0.5)
    return table.concat(texts, ", ")
end

local function read_a_book(file)
    require("apps/reader/readerui"):showReader(file) -- not every home screen leaves a file browser behind
    wait_until(function() return open_book() == file end)
    wait(0.5)
    check(open_book() == file, "the book is open")
    for _ = 1, 6 do ui():handleEvent(Event:new("GotoViewRel", 1)); wait(1.1) end
end

local function close_book()
    ui():onClose(); require("apps/filemanager/filemanager"):showFiles(OUT .. "/books")
    wait(0.6)
end

local function press(text)
    local button = find_button(top(), text)
    if button then button.callback() end
    wait(0.4)
    return button ~= nil
end

-- Takes a book off the chart on the screen, as a reader does. With a name for the pictures of its steps, if somebody wants to see them.
local function take_off(view, title, name)
    for _, isle in ipairs(view.map.isles) do if isle.book.title == title then view:show_book(isle.book) end end
    if name then wait(0.4); picture(name .. "-tapped") end
    press("Take off the chart")
    if name then picture(name .. "-asked") end
    local question, map = top(), view.map
    if not question.ok_callback then return end
    question.ok_callback(); UIManager:close(question) -- in KOReader's order
    wait_until(function() return view.map ~= map or no_message() and top() ~= view end, 15)
end

local function books_on(map) -- in the order of the islands
    local titles = {}
    for i, isle in ipairs(map and map.isles or {}) do titles[i] = isle.book.title end
    return table.concat(titles, ", ")
end

-- Yesterday, but on January 1 that is another year, with a chart of its own.
local function lately() return math.max(os.time() - 90000, os.time{ year = tonumber(os.date("%Y")), month = 1, day = 1, hour = 0 }) end

local function more_books_this_year()
    for i = 1, 3 do
        database(function(conn) conn:exec(("INSERT INTO book (id, title, authors, pages, total_read_pages, md5) VALUES (%d, 'Book %d', 'Someone', 300, 290, 'x%d')"):format(200 + i, i, i)) end)
        add_reading(200 + i, 5, lately() + i, 700)
    end
end

function stories.chart()
    local emma = write_book("emma", "Emma", "Jane", "Austen", "love_history")
    write_book("kim", "Kim", "Rudyard", "Kipling")
    wait(1)

    write("-- nothing read yet")
    check(ui().portolan ~= nil, "the plugin is loaded")
    local texts = menu_texts()
    check(texts == "Show the chart, Show a sample chart, Keep an author's books together, Draw the route from book to book, Draw a symbol for each book's genre, Put the flag on finished books, Books taken off the chart, Web address on saved pictures, How to read the chart, About Portolan", "its menu is in KOReader's, without a sleep screen where KOReader has none", texts)
    show()
    local box = top()
    check(box.text and box.text:find("no book to draw yet"), "without books it explains itself")
    picture("no-books")
    if box.ok_callback then UIManager:close(box); box.ok_callback() end
    wait(0.4)
    check(top().map and #top().map.isles == 15, "and shows the sample chart")
    picture("sample")
    check(top().sleep == nil, "a sample can't become the sleep screen")
    key("Escape")
    check(top().map == nil, "the back key closes it")

    write("-- the chart of one's own books")
    read_a_book(emma)
    close_book()
    local rows = database(function(conn) return tonumber(conn:rowexec("SELECT COUNT(*) FROM page_stat_data")) end)
    check(rows >= 4, "KOReader wrote its own statistics", rows .. " rows")
    fill_statistics(tonumber(os.date("%Y")) - 1)
    add_reading(1, 90, os.time() - 500, 900)
    more_books_this_year()
    show()
    local view = top()
    check(view.map and #view.sheets == 2 and view.at == 2, "two years, the present one in front")
    check(#view.map.isles == 4, "four books this year", #view.map.isles .. " found")
    picture("this-year")
    local own
    for _, isle in ipairs(view.map.isles) do if isle.book.title == "Emma" then own = isle end end
    check(own and own.book.current and own.book.file == emma, "the open book has the ship and knows its file")
    click((own.box[1] + own.box[3]) / 2, (own.box[2] + own.box[4]) / 2)
    check(top().title and top().title:find("Emma\nJane Austen", 1, true), "a tap on the island shows its book")
    picture("book")
    local close = find_button(top(), "Close")
    if close then close.callback() end
    wait(0.5)
    local w, h = Device.screen:getWidth(), Device.screen:getHeight()
    os.execute(("xdotool mousemove %d %d mousedown 1 mousemove %d %d mousemove %d %d mouseup 1"):format(w * 0.3, h * 0.7, w * 0.5, h * 0.7, w * 0.85, h * 0.7))
    wait_until(function() return view.at == 1 and top() == view end)
    check(top().at == 1, "a swipe turns to last year")
    check(#view.map.isles == 14, "without Emma, which was read again this year", #view.map.isles .. " books")
    picture("last-year")

    write("-- saving")
    click(view.map.margin + 8, view.map.margin + 8)
    check(find_button(top(), "Save picture") ~= nil, "a tap on the title offers the choices")
    check(not find_button(top(), "sleep screen"), "without a sleep screen here")
    picture("choices")
    local known = {}
    local function save(name)
        local button = find_button(top(), "Save picture")
        if button then button.callback() end
        wait(1.2) -- the names of the files count in seconds
        if top().text then UIManager:close(top()) end
        local folder = DataStorage:getFullDataDir() .. "/screenshots/"
        for file in lfs.dir(folder) do
            if file:match("^Portolan_") and not known[file] then
                known[file] = true
                os.execute(("cp '%s%s' '%s/pictures/%s.png'"):format(folder, file, OUT, name))
                return load_picture(folder .. file), file
            end
        end
    end
    local shown = view.map.picture:copy()
    local saved, name = save("saved")
    check(saved ~= nil, "the picture is saved", name)
    check(saved:getWidth() == w and saved:getHeight() == h, "as large as the screen, so devices that sleep behind a picture can use it as it is")
    local points, first = differing(saved, shown)
    check(points > 0 and first > h - 1 - view.map.margin * 0.68, "it differs from the chart in the lower frame only", ("%d points, the first in row %s of %d"):format(points, tostring(first), h))
    local row, changes = math.floor(h - 1 - view.map.margin * 0.41), 0
    for x = math.floor(w * 0.4), math.floor(w * 0.6) do if (saved:getPixel(x, row):getColor8().a < 128) ~= (saved:getPixel(x - 1, row):getColor8().a < 128) then changes = changes + 1 end end
    check(changes > 20, "where the address stands", changes .. " changes between ink and paper in one row")
    check(differing(view.map.picture, shown) == 0, "the chart on the display stays as it was")

    local switch = menu_item("Web address on saved pictures")
    check(switch and switch.checked_func(), "the address is on at first")
    if switch then switch.callback() end
    check(switch and not switch.checked_func(), "and can be switched off")
    click(view.map.margin + 8, view.map.margin + 8)
    saved = save("saved-without-address")
    check(saved and differing(saved, shown) == 0, "then the saved picture is the chart, point for point")

    write("-- where it comes from")
    local about = menu_item("About Portolan")
    if about then about.callback() end
    wait(0.4)
    box = top()
    check(box.text and box.text:find("Portolan " .. ui().portolan.version, 1, true), "it names its version, which a problem report needs", box.text and box.text:match("^[^\n]*"))
    check(box.text and box.text:find("github.com/wesleysmyth/portolan.koplugin", 1, true) and box.text:find("wesleysmyth.github.io/portolan.koplugin", 1, true), "and where to find the project and the web page")
    picture("about")
    if box.ok_callback then UIManager:close(box); box.ok_callback() end
    wait(0.8)
    check(top().text == "https://github.com/wesleysmyth/portolan.koplugin", "nobody has to type that on a phone: it comes as a QR code", top().text)
    picture("about-code")
    if top().text then click(w / 2, h / 2) end
    local cross = top().title_bar and top().title_bar.right_button -- KOReader's nightly builds since December 2026 close the code with this and not with any tap
    if cross then click(cross.image.dimen.x + cross.image.dimen.w / 2, cross.image.dimen.y + cross.image.dimen.h / 2) end
    check(top().map ~= nil, "and a tap leads back to the chart")

    write("-- an author's books together")
    database(function(conn) conn:exec("UPDATE book SET series = 'Sherlock Holmes #1' WHERE title = 'A Study in Scarlet'") end)
    if top().map then UIManager:close(top()) end
    local function last_year() -- the authors on last year's sheet from the first island to the last, and one book's series
        show()
        local open, authors, series = top(), {}, nil
        if not open.sheets then return "no chart" end
        open:turn(-1)
        for i, isle in ipairs(open.map.isles) do
            authors[i] = isle.book.author:match("%S+$")
            if isle.book.title == "A Study in Scarlet" then series = isle.book.series end
        end
        wait(0.5)
        picture(G_reader_settings:isTrue("portolan_by_author") and "by-author" or "by-time")
        UIManager:close(open)
        return table.concat(authors, " "), series
    end
    local by_time = "Stoker Wells Austen Stevenson Joyce Shelley Wells Brontë Doyle Conrad Dickens Doyle Stevenson Melville"
    local together = menu_item(TOGETHER)
    check(together and not together.checked_func(), "that is off at first")
    local authors, series = last_year()
    check(authors == by_time, "the islands lie in the order of reading", authors)
    check(series == "Sherlock Holmes", "the series is known from KOReader's statistics", tostring(series))
    if together then together.callback() end
    check(together and together.checked_func(), "it can be switched on")
    authors = last_year()
    check(authors == "Stoker Austen Joyce Shelley Wells Wells Brontë Conrad Dickens Doyle Doyle Stevenson Stevenson Melville", "then an author's islands are neighbours", authors)
    ui().portolan:show_sample(); wait(0.4)
    local sample = top().map and top().map.isles or {}
    check(#sample == 15 and sample[14].book.author == sample[13].book.author, "on the sample, too")
    UIManager:close(top())
    if together then together.callback() end
    authors = last_year()
    check(authors == by_time, "and switched off again, all is as before", authors)

    write("-- the route from book to book")
    local function chart_of_last_year()
        show()
        local open = top()
        if not open.sheets then return end
        open:turn(-1)
        wait(0.5)
        local map = open.map
        UIManager:close(open)
        return map
    end
    local function stops(map) -- the authors along the route
        local names = {}
        for i, leg in ipairs(map.route or {}) do names[i] = leg.from.author:match("%S+$"); names[i + 1] = leg.to.author:match("%S+$") end
        return table.concat(names, " ")
    end
    local bare = chart_of_last_year()
    local without, route = bare.picture:copy(), menu_item(ROUTE)
    check(route and not route.checked_func() and not bare.route, "that is off at first, too")
    if route then route.callback() end
    check(route and route.checked_func(), "it can be switched on")
    local map = chart_of_last_year()
    check(stops(map) == by_time, "it leads from book to book in the order of reading", stops(map))
    local points = differing(map.picture, without)
    check(points > 500, "and is on the picture", points .. " points differ")
    map.picture:writePNG(OUT .. "/pictures/route.png")
    if together then together.callback() end
    map = chart_of_last_year()
    check(map.isles[2].book.author == "Jane Austen" and stops(map) == by_time, "also while an author's islands are neighbours", stops(map))
    if together then together.callback() end
    ui().portolan:show_sample(); wait(0.4)
    check(top().map and top().map.route and #top().map.route == 14, "the sample has one, too")
    UIManager:close(top())
    if route then route.callback() end
    check(differing(chart_of_last_year().picture, without) == 0, "switched off again, the chart is as before, point for point")

    write("-- a symbol for each book's genre")
    local function look(at_emma) -- at this year's chart: the picture, and which books have which symbol
        show()
        local open, symbols = top(), {}
        for i, e in ipairs(open.map.emblems) do symbols[i] = e.book.title .. " " .. e.book.kind end
        for _, isle in ipairs(at_emma and open.map.isles or {}) do if isle.book.title == "Emma" then open:show_book(isle.book) end end
        local text = at_emma and top().title or ""
        if at_emma then wait(0.5); picture("genre"); UIManager:close(top()) end
        local copy = open.map.picture:copy() -- the picture itself is gone with its chart
        UIManager:close(open)
        return copy, table.concat(symbols, ", "), text
    end
    local genre = menu_item(GENRE)
    local plain, symbols = look()
    check(genre and not genre.checked_func() and symbols == "", "that is off at first, too", symbols)
    if genre then genre.callback() end
    check(genre and genre.checked_func(), "it can be switched on")
    local picture_with, text
    picture_with, symbols, text = look(true)
    check(symbols == "Emma love", "a book file's own genre is known, and books without a file have none", symbols)
    check(differing(picture_with, plain) > 50, "the symbol is on the picture")
    check(text:find("Genre: Romance", 1, true), "a tap on the island tells what it means", (text:gsub("\n", " / ")))
    local info = ui().bookinfo
    info:show(emma); wait(0.5)
    info:setCustomMetadata(emma, info.extendProps(require("docsettings"):open(emma):readSetting("doc_props"), emma), "keywords", "Horror tales\nGhost stories"); wait(0.5)
    info.kvp_widget:onClose(); wait(0.3)
    _, symbols = look()
    check(symbols == "Emma horror", "keywords that a reader has changed in KOReader count", symbols)
    ui().portolan:show_sample(); wait(0.4)
    check(top().map and #top().map.emblems == 12, "the sample has them, too", top().map and #top().map.emblems .. " symbols")
    top().map.picture:writePNG(OUT .. "/pictures/sample-genre.png")
    UIManager:close(top())
    if genre then genre.callback() end
    check(differing(look(), plain) == 0, "switched off again, the chart is as before, point for point")
end

function stories.sleep()
    local kim = write_book("kim", "Kim", "Rudyard", "Kipling") -- not among the sample's books
    Device.supportsScreensaver = function() return true end -- the desktop build has the code but not the button
    local Screensaver = require("ui/screensaver")
    local Sleep = require("portolan/sleep")
    ui().menu.tab_item_table = nil; ui().menu.menu_items.portolan = nil; ui().portolan:addToMainMenu(ui().menu.menu_items)
    fill_statistics(tonumber(os.date("%Y")) - 1)
    more_books_this_year()

    write("-- sleep screen")
    local texts = menu_texts()
    check(texts:find("Use as sleep screen", 1, true), "the menu offers it", texts)
    check(not Sleep.is_on() and lfs.attributes(Sleep.file) == nil, "off at first, no picture")
    ui().portolan:set_sleep_screen(true)
    wait_until(no_message)
    check(Sleep.is_on() and G_reader_settings:readSetting("screensaver_type") == "document_cover", "KOReader's own setting points to the chart")
    local first = read(Sleep.file)
    check(first and first:sub(2, 4) == "PNG", "the picture is there")
    Screensaver:setup(); Screensaver:show()
    wait(1)
    picture("asleep")
    os.execute(("compare -metric AE '%s/pictures/asleep.png' '%s' null: 2> '%s/compare.txt'"):format(OUT, Sleep.file, OUT))
    local differ = read(OUT .. "/compare.txt") or "?"
    check(tonumber(differ:match("^[%d.e+]+")) == 0, "the sleeping screen is the chart, point for point, without KOReader's message on it", differ .. " points differ")
    Screensaver:close()
    wait(0.5)
    local paper_w, paper_h = Device.screen:getWidth(), Device.screen:getHeight()
    local sheets = ui().portolan:sheets(paper_w, paper_h, function() end)
    local plain = require("portolan/painter").paint(sheets[require("portolan/logbook").front(sheets)], paper_w, paper_h)
    check(differing(load_picture(Sleep.file), plain.picture) == 0, "and there is no address on it")

    write("-- no room on the device")
    local open = io.open
    io.open = function(name, mode) -- half a file, and then Linux says for every byte that the disk is full
        if mode ~= "wb" then return open(name, mode) end
        local f = open(name, "wb"); f:write(first:sub(1, math.floor(#first / 2))); f:close()
        return open("/dev/full", "wb")
    end
    check(not Sleep.save(plain, "half") and read(Sleep.file) == first and Sleep.is_old("half"), "half a picture never replaces a good one")
    ui().portolan:save_picture(plain, { year = "1999" })
    local small = require("ffi/blitbuffer").new(8, 8)
    check(not require("portolan/painter").save({ picture = small, weeks = {} }, OUT .. "/small.png") and not read(OUT .. "/small.png"), "nor a picture so small that the device only complains when the file is closed")
    io.open = open
    wait(0.3)
    check(top().text and top().text:find("Could not save", 1, true), "saving half a picture is reported", top().text)
    UIManager:close(top())
    local names = {}
    for name in lfs.dir(DataStorage:getFullDataDir() .. "/screenshots") do names[#names + 1] = name end
    check(not table.concat(names, " "):find("Portolan_1999", 1, true), "and not left lying around")
    ui().portolan:set_sleep_screen(false)
    local save = Sleep.save
    Sleep.save = function() return false end
    ui().portolan:set_sleep_screen(true)
    wait(0.5)
    check(not Sleep.is_on() and top().text and top().text:find("could not be saved", 1, true), "without room the sleep screen stays off and says why", top().text)
    UIManager:close(top())
    Sleep.save = save
    ui().portolan:set_sleep_screen(true)
    wait_until(no_message)

    write("-- redrawing in the background")
    ui():handleEvent(Event:new("Resume"))
    wait(1.5)
    check(read(Sleep.file) == first, "waking up twice on one day changes nothing")
    add_reading(201, 6, os.time() - 60, 900)
    Sleep.notes:saveSetting("day", "2000-01-01")
    local longest, last, beating = 0, time.now(), true
    local function beat() local now = time.now(); longest = math.max(longest, time.to_ms(now - last)); last = now; if beating then UIManager:scheduleIn(0.01, beat) end end
    beat()
    ui():handleEvent(Event:new("Resume"))
    wait_until(function() return read(Sleep.file) ~= first end, 15)
    beating = false
    check(read(Sleep.file) ~= first, "the next day, after more reading, it is drawn again")
    check(longest < 400, "the reader never waits long for it", ("longest wait %d ms"):format(longest))
    local saving, moments = false, 0
    Sleep.save = function(...) saving = true; local saved = save(...); saving = false; return saved end
    ui().portolan:draw_sleep_screen(function() if saving then moments = moments + 1 end end)
    Sleep.save = save
    check(moments >= 10, "not even while the picture is saved, however slow the device is", moments .. " moments")
    check(Sleep.is_on(), "and stays on")

    write("-- an author's books together")
    local by_time, together = read(Sleep.file), menu_item(TOGETHER)
    if together then together.callback() end
    wait_until(function() return read(Sleep.file) ~= by_time end, 15)
    check(read(Sleep.file) ~= by_time, "the sleep screen follows the switch without waiting for the next book")
    if together then together.callback() end
    wait_until(function() return read(Sleep.file) == by_time end, 15)
    check(read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "and back, to the same picture as before")
    local route = menu_item(ROUTE)
    if route then route.callback() end
    wait_until(function() return read(Sleep.file) ~= by_time end, 15)
    check(read(Sleep.file) ~= by_time, "it follows the switch for the route as well")
    if route then route.callback() end
    wait_until(function() return read(Sleep.file) == by_time end, 15)
    check(read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "and back")
    local genre = menu_item(GENRE)
    local function drawn_as() return Sleep.notes:readSetting("mark") end
    if genre then genre.callback() end
    wait_until(function() return drawn_as():find("with kinds", 1, true) end, 15)
    check(drawn_as():find("with kinds", 1, true), "and the switch for the symbols", drawn_as())
    if genre then genre.callback() end
    wait_until(function() return not Sleep.is_old(require("portolan/source").mark()) end, 15)
    check(read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "and back again")
    local flag = menu_item(FLAG)
    if flag then flag.callback() end
    wait_until(function() return read(Sleep.file) ~= by_time end, 15)
    check(read(Sleep.file) ~= by_time, "it follows the switch for the flag, too")
    if flag then flag.callback() end
    wait_until(function() return read(Sleep.file) == by_time end, 15)
    check(read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "and back")
    show()
    local view = top()
    take_off(view, "Book 2")
    UIManager:close(view)
    local source, OFF_NOW = require("portolan/source"), " without Book 2\nSomeone"
    wait_until(function() return not Sleep.is_old(source.mark() .. OFF_NOW) end, 15)
    local without = read(Sleep.file)
    check(without ~= by_time and not Sleep.is_old(source.mark() .. OFF_NOW), "a book taken off the chart leaves the sleep screen, too, without waiting for the next book")
    local line = menu_item(OFF).sub_item_table_func()[1]
    local pauses = 0
    ui().portolan:draw_sleep_screen(function() pauses = pauses + 1; if pauses == 1 and line then line.callback() end end) -- brought back as soon as the drawing has begun
    check(read(Sleep.file) == without and not Sleep.is_old(source.mark() .. OFF_NOW), "a drawing that has begun goes on with the books it began with, and is kept as such")
    wait_until(function() return read(Sleep.file) == by_time end, 15)
    check(read(Sleep.file) == by_time and not Sleep.is_old(source.mark()), "and then the book is back there as well")
    local Quietly = require("portolan/quietly")
    local run = Quietly.run
    Quietly.run = function() end -- KOReader is closed before anything is drawn
    if line then line.callback() end
    Quietly.run = run
    check(read(Sleep.file) == by_time and not Sleep.drawn_today(), "closed too early, KOReader still knows that the picture is old")
    ui():handleEvent(Event:new("Resume"))
    wait_until(function() return read(Sleep.file) == without end, 15)
    check(read(Sleep.file) == without, "and makes up for it when it wakes")
    if line then line.callback() end
    wait_until(function() return read(Sleep.file) == by_time end, 15)
    local function colours(on) -- as KOReader's own menu does it
        G_reader_settings:saveSetting("color_rendering", on)
        UIManager:broadcastEvent(Event:new("ColorRenderingUpdate"))
    end
    for day = 1, 9 do add_reading(202, 10 + day, os.time() - day * 86400, 700) end -- long enough for the tent of a week
    ui().portolan:freshen()
    wait_until(function() return not Sleep.is_old(require("portolan/source").mark()) end, 15)
    local grey = read(Sleep.file)
    colours(true)
    check(not Sleep.drawn_today(), "after KOReader's switch for colours the picture counts as old at once: a Kobo restarts then, and nothing may get lost")
    wait_until(Sleep.drawn_today, 15)
    local coloured, red = load_picture(Sleep.file), 0
    for y = 0, coloured:getHeight() - 1 do for x = 0, coloured:getWidth() - 1 do local c = coloured:getPixel(x, y):getColorRGB24(); if c.r ~= c.g then red = red + 1 end end end
    check(red > 20, "it is drawn again, with red tents", red .. " red points")
    check(drawn_as():find("in colour", 1, true), "and is known as one in colour, or a change of mind while it is being drawn would go unnoticed", drawn_as())
    colours(false)
    wait_until(Sleep.drawn_today, 15)
    check(grey ~= by_time and read(Sleep.file) == grey, "and back in grey")
    by_time = grey
    local portolan, draw, pictures = ui().portolan, ui().portolan.draw_sleep_screen, 0
    portolan.draw_sleep_screen = function(self, pause)
        pictures = pictures + 1
        local first = pictures == 1
        return draw(self, function()
            if first then first = false; together.callback() end -- switched back while the first picture is being drawn
            pause()
        end)
    end
    if together then together.callback() end
    wait_until(function() return pictures == 2 and read(Sleep.file) == by_time end, 10)
    check(pictures == 2 and read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "a second change of mind isn't lost", pictures .. " pictures drawn")
    portolan.draw_sleep_screen = nil
    ui().portolan:draw_sleep_screen(function() G_reader_settings:makeTrue("portolan_by_author") end) -- switched as soon as the drawing has begun
    G_reader_settings:delSetting("portolan_by_author")
    check(read(Sleep.file) == by_time and not Sleep.is_old(require("portolan/source").mark()), "a picture is kept under the order in which it was drawn")

    write("-- after closing a book")
    local before = read(Sleep.file)
    read_a_book(kim)
    add_reading(database(function(conn) return tonumber(conn:rowexec("SELECT id FROM book WHERE title = 'Kim'")) end), 90, os.time() - 500, 900)
    check(read(Sleep.file) == before, "nothing is drawn while one reads")
    close_book()
    wait_until(function() return read(Sleep.file) ~= before end, 15)
    check(read(Sleep.file) ~= before and not Sleep.is_old(require("portolan/source").mark()), "the picture is drawn again, with everything read by now")

    write("-- switching off")
    ui().portolan:set_sleep_screen(false)
    check(G_reader_settings:readSetting("screensaver_type") == "cover" and G_reader_settings:hasNot("screensaver_document_cover") and G_reader_settings:isTrue("screensaver_show_message"),
        "the old sleep screen is back, with its message")
    ui().portolan:set_sleep_screen(true); wait_until(no_message)
    G_reader_settings:saveSetting("screensaver_type", "disable") -- what KOReader's own menu does
    check(not Sleep.is_on(), "choosing another one in KOReader switches this one off")
    ui().portolan:freshen() -- as after the next book
    check(G_reader_settings:readSetting("screensaver_type") == "disable" and G_reader_settings:isTrue("screensaver_show_message"), "that choice is left alone, and the message is back, too")
    G_reader_settings:saveSetting("screensaver_type", "document_cover"):saveSetting("screensaver_document_cover", "/mine.png")
    ui().portolan:set_sleep_screen(true); wait_until(no_message)
    G_reader_settings:saveSetting("screensaver_type", "cover")
    ui().portolan:freshen()
    check(G_reader_settings:readSetting("screensaver_document_cover") == "/mine.png", "a picture of one's own is still set after a detour", tostring(G_reader_settings:readSetting("screensaver_document_cover")))
    ui().portolan:set_sleep_screen(true); wait_until(no_message)
    Sleep.notes:delSetting("before")
    ui().portolan:set_sleep_screen(false)
    check(not Sleep.is_on() and G_reader_settings:isTrue("screensaver_show_message"), "with its notes lost, it can still be switched off, and the message is there")
    G_reader_settings:saveSetting("screensaver_type", "cover")
    ui().portolan:set_sleep_screen(true); wait_until(no_message)
    local others = {}
    for _, sheet in ipairs(ui().portolan:sheets(paper_w, paper_h, function() end)) do for _, book in ipairs(sheet.books) do if book.title ~= "Kim" then others[book.name] = true end end end
    G_reader_settings:saveSetting("portolan_off_chart", others)
    show()
    view = top()
    check(Sleep.is_on() and books_on(view.map) == "Kim", "one book is left", books_on(view.map))
    take_off(view, "Kim")
    check(not Sleep.is_on() and G_reader_settings:readSetting("screensaver_type") == "cover", "when the last book is taken off, the device doesn't go on sleeping behind a chart that shows it")
end

function stories.signs()
    local Stamps, Red, Screen = require("portolan/stamps"), require("portolan/red"), Device.screen
    wait_until(function() return not no_message() end, 3); wait_until(no_message) -- KOReader says something about its database when it starts for the first time
    fill_statistics(tonumber(os.date("%Y")) - 1)
    local function guide()
        local item = menu_item("How to read the chart")
        if item then item.callback() end
        wait(0.4)
        local text = top().text or ""
        UIManager:close(top())
        return text
    end

    write("-- the flag for finished books")
    local function signs() -- in the order of the islands
        local names, stamps = {}, { flag = Stamps.flag, cross = Stamps.cross }
        for name, stamp in pairs(stamps) do Stamps[name] = function(...) names[#names + 1] = name; stamp(...) end end
        show()
        Stamps.flag, Stamps.cross = stamps.flag, stamps.cross
        local open = top()
        if not open.map then return "no chart" end
        for i, isle in ipairs(open.map.isles) do if not isle.shape then table.insert(names, i, "wreck") end end
        local copy = open.map.picture:copy()
        picture(G_reader_settings:isTrue("portolan_flag_when_done") and "flags" or "crosses")
        UIManager:close(open)
        return table.concat(names, " "), copy
    end
    local flag = menu_item(FLAG)
    check(flag and not flag.checked_func(), "that is off at first")
    local usual, before = signs()
    check(usual:find("cross", 1, true) and select(2, usual:gsub("flag", "")) == 2, "the finished books have a cross, the two others have a flag", usual)
    check(guide():find("\nCross: finished\nFlag: this is how far you got\n", 1, true), "and the guide says so")
    if flag then flag.callback() end
    check(flag and flag.checked_func(), "it can be switched on")
    local swapped = signs()
    check(swapped == usual:gsub("cross", "CROSS"):gsub("flag", "cross"):gsub("CROSS", "flag"), "then the signs have changed places", swapped)
    check(guide():find("\nFlag: finished\nCross: this is how far you got\n", 1, true), "and the guide says that as well")
    if flag then flag.callback() end
    local again, after = signs()
    check(again == usual and differing(after, before) == 0, "switched off again, the chart is as before, point for point")

    write("-- a screen with colours")
    local w, h, hints, refresh = Screen:getWidth(), Screen:getHeight(), {}, Screen.refreshFullImp
    function Screen.refreshFullImp(self, x, y, wide, high, hint) hints[#hints + 1] = tostring(hint); return refresh(self, x, y, wide, high, hint) end
    local function look(bb, map, night) -- how many points are red, how many blue, how many of either lie outside the tents of the weeks, and how many are lighter or darker than the chart is
        local inside, red, blue, outside, wrong = {}, 0, 0, 0, 0
        Red.each(map.weeks, w, h, function(x, y) inside[y * w + x] = true end)
        for y = 0, h - 1 do for x = 0, w - 1 do
            local c = bb:getPixel(x, y):getColorRGB24()
            local r, g, b = tonumber(c.r), tonumber(c.g), tonumber(c.b)
            if r ~= g or g ~= b then
                if r > b then red = red + 1 else blue = blue + 1 end
                if not inside[y * w + x] then outside = outside + 1 end
                local tone = map.ink.px[y * w + x]
                if math.abs(0.299 * math.max(r, b) + 0.587 * g + 0.114 * math.min(r, b) - (night and 255 - tone or tone)) > 3 then wrong = wrong + 1 end
            end
        end end
        return red, blue, outside, wrong
    end
    Screen.hw_dithering = true -- as on those e-readers. Elsewhere KOReader keeps the hint to itself
    show()
    local grey = top()
    check(#grey.map.weeks > 5 and look(Screen.bb, grey.map) == 0, "without colours the chart is grey", #grey.map.weeks .. " tents for weeks")
    check(#hints > 0 and hints[#hints] ~= "true", "and refreshes as it always did", hints[#hints])
    UIManager:close(grey)
    check(guide():find("large filled tent: a week", 1, true), "the guide calls the large tents filled")

    G_reader_settings:makeTrue("color_rendering") -- KOReader's own switch
    show()
    local view = top()
    local red, blue, outside, wrong = look(Screen.bb, view.map)
    check(red > 20 * #view.map.weeks and blue == 0, "with colours the tents of the weeks are red", red .. " red points")
    check(outside == 0, "and nothing else is", outside .. " outside")
    check(wrong == 0, "the red is as bright as the grey was", wrong .. " points are not")
    check(hints[#hints] == "true", "the refresh says that this is a picture, or an e-ink screen with colours would show it in grey", hints[#hints])
    picture("colours")

    click(view.map.margin + 8, view.map.margin + 8)
    local button, saved = find_button(top(), "Save picture"), nil
    if button then button.callback() end
    wait(0.6)
    local file = top().text and top().text:match("/%S+%.png")
    UIManager:close(top()); wait(0.5)
    saved = file and load_picture(file)
    local others = 0
    for y = 0, saved and h - 1 - math.ceil(view.map.margin) or -1 do for x = 0, w - 1 do -- the address stands below
        local a, b = saved:getPixel(x, y):getColorRGB24(), Screen.bb:getPixel(x, y):getColorRGB24()
        if math.abs(a.r - b.r) > 4 or math.abs(a.g - b.g) > 4 or math.abs(a.b - b.b) > 4 then others = others + 1 end
    end end
    local kept = saved and look(saved, view.map) or 0 -- the darkest red may round to black
    check(kept > 0.95 * red and others == 0, "a saved picture has the same colours", ("%s, %d red points, %d other than on the screen"):format(tostring(file), kept, others))
    if file then os.execute(("cp '%s' '%s/pictures/saved-in-colour.png'"):format(file, OUT)) end

    local swaps = Device.hasBGRFrameBuffer
    Device.hasBGRFrameBuffer = function() return true end -- as on some Kobos, whose screens want blue first
    UIManager:setDirty(view, "full"); wait(0.5)
    local none, first = look(Screen.bb, view.map)
    check(none == 0 and first == red, "where the screen wants blue first it gets blue first", first .. " points")
    Device.hasBGRFrameBuffer = swaps

    Screen:toggleNightMode(); UIManager:setDirty(view, "full"); wait(0.5)
    local inverted = Screen.bb:getInverse()
    Screen.bb:setInverse(0) -- what the glass shows, not what was meant
    local by_night, cyan, _, off = look(Screen.bb, view.map, true)
    picture("night")
    Screen.bb:setInverse(inverted)
    check(inverted == 1 and by_night > 0.95 * red and cyan == 0 and off == 0, "in night mode red stays red, on a dark sea", ("%d red points, %d cyan, %d with a wrong brightness"):format(by_night, cyan, off))
    Screen:toggleNightMode(); UIManager:setDirty(view, "full"); wait(0.5)
    check(look(Screen.bb, view.map) == red, "and by day all is as before")
    local Blitbuffer, Painter = require("ffi/blitbuffer"), require("portolan/painter") -- off the edge: a small screen in the middle of a larger piece of memory, whose rest has to stay white
    local memory = Blitbuffer.new(w, 3 * h, Blitbuffer.TYPE_BBRGB32); memory:fill(Blitbuffer.COLOR_WHITE)
    local spoilt = 0
    for _, at in ipairs{ { 0, -h / 2 }, { 0, h / 2 }, { -w / 2, 0 }, { w / 2, 0 } } do Painter.show(view.map, memory:viewport(0, h, w, h), math.floor(at[1]), math.floor(at[2])) end
    for y = 0, 3 * h - 1 do if y < h or y >= 2 * h then for x = 0, w - 1 do if memory:getPixel(x, y):getColor8().a ~= 255 then spoilt = spoilt + 1 end end end end
    check(spoilt == 0, "red never lands beside the screen, wherever the chart is put", spoilt .. " points")
    UIManager:close(view)
    check(guide():find("large red tent: a week", 1, true), "the guide calls them red here")
    ui().portolan:show_sample(); wait(0.4); picture("sample-colours"); UIManager:close(top())
    G_reader_settings:makeFalse("color_rendering")
    Screen.refreshFullImp, Screen.hw_dithering = refresh, nil
    ui().portolan:show_sample(); wait(0.4); picture("sample"); UIManager:close(top())
    if flag then flag.callback() end
    ui().portolan:show_sample(); wait(0.4); picture("sample-flags"); UIManager:close(top())
end

function stories.book()
    local emma = write_book("emma", "Emma", "Jane", "Austen")
    wait(1)
    write("-- from the island into the book")
    read_a_book(emma)
    close_book()
    add_reading(1, 90, os.time() - 500, 900)
    show()
    check(top().map and #top().map.isles == 1, "one book, one island")
    picture("one-book")
    top():show_book(top().map.isles[1].book)
    wait(0.5)
    local open = find_button(top(), "Open book")
    check(open ~= nil, "the book can be opened")
    if open then open.callback() end
    wait_until(function() return open_book() == emma end)
    wait(0.5)
    check(open_book() == emma, "and opens")

    write("-- inside a book")
    ui():handleEvent(Event:new("GotoPercent", 60))
    wait(1)
    show()
    local view = top()
    check(view.map ~= nil, "the chart opens there, too")
    local far = view.map and view.map.isles[1].book.read or 0
    check(far > 0.5 and far < 0.7, "and shows how far one is by now", ("%.2f"):format(far))
    picture("inside-a-book")
    if view.map then view:onClose() end
    wait(0.5)
    close_book()

    write("-- a book taken off the chart")
    fill_statistics(tonumber(os.date("%Y")) - 1)
    database(function(conn) -- a file with somebody's highlights, exported into the folder with the books
        conn:exec("INSERT INTO book (id, title, authors, pages, total_read_pages, md5) VALUES (300, 'James Joyce - Ulysses', 'N/A', 40, 40, 'notes')")
        conn:exec("INSERT INTO page_stat_data (id_book, page, start_time, duration, total_pages) SELECT 300, 1, MAX(start_time) + 3600, 700, 40 FROM page_stat_data WHERE id_book = (SELECT id FROM book WHERE title = 'Ulysses')")
    end)
    more_books_this_year()
    local function statistics() return database(function(conn) return ("%d books, %d seconds"):format(tonumber(conn:rowexec("SELECT COUNT(*) FROM book")), tonumber(conn:rowexec("SELECT SUM(duration) FROM page_stat_data"))) end) end
    local off = menu_item(OFF)
    check(off and not off.enabled_func() and #off.sub_item_table_func() == 0, "nothing is off the chart at first, and the menu shows that")
    show()
    view = top()
    check(books_on(view.map) == "Book 1, Book 2, Book 3, Emma", "four books this year", books_on(view.map))
    local whole, all_read = view.map.picture:copy(), statistics()
    local box = view.map.isles[2].box
    click((box[1] + box[3]) / 2, (box[2] + box[4]) / 2)
    picture("book-two")
    check(press("Take off the chart"), "a tap on an island offers to take it off")
    local question = top()
    check(question.text and question.text:find("Book 2", 1, true) and question.text:find("Nothing is deleted", 1, true), "it asks first, and says that nothing gets lost", question.text and question.text:gsub("\n+", " / "))
    picture("take-off")
    UIManager:close(question); wait(0.4)
    check(top() == view and books_on(view.map) == "Book 1, Book 2, Book 3, Emma" and not off.enabled_func(), "whoever thinks better of it still has all four")
    take_off(view, "Book 2")
    check(top() == view and books_on(view.map) == "Book 1, Book 3, Emma", "the chart on the screen goes on without the book", books_on(view.map))
    picture("without-book-two")
    view:turn(-1); wait(0.4)
    picture("notes-before")
    local before = #view.map.isles
    take_off(view, "James Joyce - Ulysses", "notes")
    check(top() == view and view.at == 1 and before == 15 and #view.map.isles == 14, "exported notes leave last year's sheet, and one stays there", #view.map.isles .. " books")
    check(books_on(view.map):find("Ulysses", 1, true) and not books_on(view.map):find("James Joyce -", 1, true), "the book itself stays")
    picture("notes-after")
    UIManager:close(view)
    check(statistics() == all_read and lfs.attributes(emma, "mode") == "file", "KOReader's statistics are as before", statistics())
    local kept = {}
    G_reader_settings:flush()
    for name in pairs(require("luasettings"):open(G_reader_settings.file):readSetting("portolan_off_chart") or {}) do kept[#kept + 1] = name end
    table.sort(kept)
    check(table.concat(kept, "|") == "Book 2\nSomeone|James Joyce - Ulysses\n", "the choice is in KOReader's settings file, line breaks and all", (table.concat(kept, "|"):gsub("\n", ", ")))

    local menu = ui().menu
    menu:onShowMenu(); wait(0.5)
    local touch = menu.menu_container[1]
    for _, tab in ipairs(menu.tab_item_table) do for _, item in ipairs(tab) do if item.text and item.text:find("Portolan", 1, true) then touch:onMenuSelect(item) end end end
    wait(0.4); picture("menu-with-list")
    off = menu_item(OFF)
    check(off.enabled_func(), "the menu has a list of them now")
    touch:onMenuSelect(off); wait(0.4)
    local lines = touch.item_table
    check(#lines == 2 and lines[1].text == "Book 2, Someone" and lines[2].text == "James Joyce - Ulysses" and lines[1].checked_func() and lines[2].checked_func(), "with their authors and a tick each", #lines .. " lines")
    picture("list")
    touch:onMenuSelect(lines[1]); wait(0.4)
    check(not lines[1].checked_func() and lines[2].checked_func() and #touch.item_table == 2, "without its tick a book is back, and its line is still there for second thoughts")
    picture("list-unticked")
    menu:onCloseFileManagerMenu(); wait(0.4)
    check(#off.sub_item_table_func() == 1, "until the next time")
    show()
    check(books_on(top().map) == "Book 1, Book 2, Book 3, Emma" and differing(top().map.picture, whole) == 0, "the chart is the same as before, point for point")
    UIManager:close(top())
    read_a_book(emma)
    show()
    view = top()
    check(books_on(view.map):find("Book 3", 1, true), "inside an open book")
    take_off(view, "Book 3")
    check(top() == view and not books_on(view.map):find("Book 3", 1, true) and books_on(view.map):find("Emma", 1, true), "a book can be taken off as well", books_on(view.map))
    UIManager:close(view)
    lines = menu_item(OFF).sub_item_table_func()
    check(#lines == 2 and lines[1].text == "Book 3, Someone", "and the menu there has the list, too", #lines .. " lines")
    for _, line in ipairs(lines) do line.callback() end
    check(G_reader_settings:hasNot("portolan_off_chart"), "nothing is left in the settings when all are back")
    close_book()
    ui().portolan:show_sample(); wait(0.4)
    local sample = top()
    sample:show_book(sample.map.isles[1].book); wait(0.4)
    check(find_button(top(), "Close") and not find_button(top(), "Take off the chart"), "the books of the sample stay where they are")
    UIManager:close(top()); UIManager:close(sample)

    write("-- the last book")
    G_reader_settings:delSetting("portolan_off_chart")
    local others = {}
    for _, sheet in ipairs(ui().portolan:sheets(Device.screen:getWidth(), Device.screen:getHeight(), function() end)) do
        for _, book in ipairs(sheet.books) do if book.title ~= "Emma" then others[book.name] = true end end
    end
    G_reader_settings:saveSetting("portolan_off_chart", others)
    show()
    view = top()
    check(books_on(view.map) == "Emma", "only Emma is left", books_on(view.map))
    take_off(view, "Emma")
    check(top().text and top().text:find("no book to draw.", 1, true) and top().text:find("bring back", 1, true), "without her there is no chart, and it says how to get one again", top().text and top().text:gsub("\n+", " / "))
    picture("none-left")
    UIManager:close(top()); wait(0.3)
    check(not top().map, "no empty chart stays behind")
    G_reader_settings:delSetting("portolan_off_chart")

    write("-- broken statistics")
    os.rename(DataStorage:getSettingsDir() .. "/statistics.sqlite3", OUT .. "/statistics.sqlite3")
    local f = io.open(DataStorage:getSettingsDir() .. "/statistics.sqlite3", "w"); f:write("this is not a database"); f:close()
    show()
    check(top().text and top().text:find("statistics can't be read", 1, true), "a damaged database is called just that, without a crash", top().text)
end

-- The chart as a card on a home screen that somebody else has made: the real one, which run.sh has put beside Portolan.
-- Only Bookshelf lets another plugin put it there. Elsewhere Portolan's menu tells the way, and the story takes a short cut.
local function line(text) -- of Portolan's menu, asked for directly, for ZenOS has a menu of its own
    local menu = {}
    ui().portolan:addToMainMenu(menu)
    for _, item in ipairs(menu.portolan.sub_item_table) do if item.text == text then return item end end
end
local ON_HOME = { bookshelf = "Show on the home screen of Bookshelf", simpleui = "Show on the home screen of Simple UI", zenos = "Show on the home screen of ZenOS" }
local WAY = { simpleui = "Add Module", zenos = "Widgets" }
local PUT_ON = {
    simpleui = function()
        local store = require("infra/sui_store")
        store:saveSetting("simpleui_hs_portolan_chart_enabled", true)
        for _, other in ipairs{ "currently", "recent" } do store:saveSetting("simpleui_hs_" .. other .. "_enabled", false) end
        require("engines/sui_screen_engine").refreshAllLiveImmediate(false)
    end,
    bookshelf = function() line(ON_HOME.bookshelf).callback() end,
    zenos = function()
        local store = require("config/preset_store")
        local home = store.getSettings("home")
        home.active_preset, home.rows.enabled = nil, { datetime = true, portolan_chart = true }
        store.saveSettings("home", home)
        rawget(_G, "__ZENOS_REGISTER_HOME_ITEM")("somebody.else", function() end) -- anything new makes it build its page again
    end,
}

function stories.home()
    local Card, Painter = require("portolan/card"), require("portolan/painter")
    local built, painted = {}, 0
    local new, paint = Card.new, Painter.paint
    Card.new = function(...) local card = new(...); built[#built + 1] = card; return card end
    Painter.paint = function(...) painted = painted + 1; return paint(...) end
    local function newest() return built[#built] end
    local function shown() return newest() and newest().painted end -- a picture, false without a book
    local emma = write_book("emma", "Emma", "Jane", "Austen", "love_history")
    write_book("kim", "Kim", "Rudyard", "Kipling")
    local name = os.getenv("DRIVE_HOME")
    local function to_home()
        if open_book() then ui():handleEvent(Event:new("Home")); wait_until(function() return not open_book() end) end
        if name == "zenos" then require("dispatcher"):execute{ zen_ui_show_home = true } end
        wait(1.5)
    end
    -- Looks for the card's picture on the screen, for some home screens paint a card elsewhere first and don't say where it ends up.
    -- Returns how many points differ there, in percent, and the place.
    local function on_screen(card)
        if type(card.painted) ~= "table" then return 100 end
        os.execute(("import -window root '%s/now.png'"):format(OUT))
        local screen = load_picture(OUT .. "/now.png")
        local function other(x, y, px, py) return math.abs(screen:getPixel(x + px, y + py):getColor8().a - card.painted.picture:getPixel(px, py):getColor8().a) > 8 end
        for y = 0, screen:getHeight() - card.h do for x = 0, screen:getWidth() - card.w do
            local wrong = 0
            for k = 1, 120 do
                if other(x, y, k * 97 % card.w, k * 57 % card.h) then wrong = wrong + 1 end
                if wrong > 4 then break end
            end
            if wrong <= 4 then
                local points = 0
                for py = 0, card.h - 1 do for px = 0, card.w - 1 do if other(x, y, px, py) then points = points + 1 end end end
                if points < card.w * card.h * 0.03 then return points / (card.w * card.h) * 100, x, y end
            end
        end end
        return 100
    end
    wait(4)
    if name ~= "bookshelf" then UIManager:close(top()); wait(0.5) end -- their welcome
    to_home()

    write("-- before anything was read")
    for other, text in pairs(ON_HOME) do check((line(text) ~= nil) == (other == name), other == name and "Portolan's menu has a line for this home screen" or "and none for " .. other) end
    if WAY[name] then
        line(ON_HOME[name]).callback()
        wait(0.5)
        check(top().text and top().text:find(WAY[name], 1, true), "which tells the way to the card")
        picture("way")
        UIManager:close(top()); wait(0.5)
    end
    local ok, err = pcall(PUT_ON[name])
    check(ok, "the card can be put on the home screen", err and tostring(err))
    if name == "bookshelf" then
        local Kit, tick = require("lib/bookshelf_module_kit"), line(ON_HOME.bookshelf)
        check(tick.checked_func() and Kit.onHomeShelf("portolan_chart"), "with one tap, and then the line has a tick")
        tick.callback()
        check(not tick.checked_func() and not Kit.onHomeShelf("portolan_chart"), "a second tap takes it off again")
        local put = Kit.setOnHomeShelf
        Kit.setOnHomeShelf = function() return false end -- what it says where no shelf holds books
        tick.callback()
        wait(0.5)
        check(top().text and top().text:find("Bookshelf", 1, true) and not tick.checked_func(), "if Bookshelf has no place for it, the reader is told")
        UIManager:close(top()); wait(0.5)
        Kit.setOnHomeShelf = put
        tick.callback()
    end
    wait_until(function() return shown() == false end)
    check(shown() == false, "without books the card says so", #built .. " built")
    wait(1)
    picture("no-books")

    write("-- the card")
    read_a_book(emma)
    fill_statistics(os.date("%Y"))
    to_home()
    wait_until(shown, 20)
    local card, before = newest(), shown()
    check(before, "after the first books it shows a chart", ("%d x %d"):format(card.w, card.h))
    wait(1.5)
    picture("card")
    local off, at_x, at_y = on_screen(card)
    check(at_x, "and that is what stands on the screen", ("%.2f %% of the points differ"):format(off))
    local built_so_far, painted_so_far = #built, painted
    wait(4)
    check(#built == built_so_far and painted == painted_so_far, "then it leaves the device alone", ("%d built, %d drawn"):format(#built, painted))
    local function upvalue(f, name) for i = 1, 60 do local n, v = debug.getupvalue(f, i); if n == name or not n then return v end end end
    local memory = upvalue(upvalue(Card.last, "kept"), "cards")
    for size in pairs(memory) do memory[size] = nil end -- as after a new start of KOReader
    local again = Card.last(card.w, card.h)
    check(again and again ~= before and differing(again.picture, before.picture) == 0 and #again.weeks == #before.weeks, "after a new start of KOReader the same picture is there again")
    require("portolan/homes").freshen(); wait(1.5)
    check(painted == painted_so_far, "and isn't drawn a second time")
    local tries = 0
    local broken = { mark = function() return "something new" end, draw = function() tries = tries + 1; error("a damaged file") end }
    for _ = 1, 3 do Card.freshen(60, 40, broken); wait(0.5) end
    check(Card.last(60, 40) == "failed" and tries == 1, "a chart that can't be drawn says so and isn't tried again and again", tries .. " tried")

    write("-- a tap")
    click((at_x or 0) + card.w / 2, (at_y or 0) + card.h / 2)
    wait_until(function() return top().map end)
    check(top().map and top().dimen.w == Device.screen:getWidth(), "a tap shows the whole chart")
    picture("tapped")
    key("Escape")
    check(not top().map, "and the back key leads back")

    write("-- with keys")
    local function on_card()
        local home = top()
        if name == "zenos" then
            local target = home._zen_home_focus_targets and home._zen_home_focus_targets[home._zen_home_focus_index]
            return target and target.component_id == "portolan_chart"
        elseif name == "bookshelf" then
            return home._cursorModule and home:_cursorModule()
        end
        local _, stop = home:focusedStop()
        return stop and stop.id == "portolan_chart"
    end
    local presses = 0
    while not on_card() and presses < 10 do key("Down"); presses = presses + 1 end
    check(on_card(), "the arrow keys reach the card", presses .. " presses")
    picture("keys")
    key("Return")
    wait_until(function() return top().map end)
    check(top().map, "and Enter shows the whole chart")
    key("Escape")

    write("-- a book opened from there")
    click((at_x or 0) + card.w / 2, (at_y or 0) + card.h / 2)
    wait_until(function() return top().map end)
    local view, book = top(), nil
    for _, isle in ipairs(view.map.isles) do if isle.book.title == "Emma" then book = isle.book end end
    check(book and book.file == emma, "the island knows its book")
    view:onClose(); view.on_open(emma) -- as its button does, which some home screens give another look
    wait_until(function() return open_book() == emma end)
    check(open_book() == emma, "and it opens")
    to_home()

    write("-- after more reading")
    more_books_this_year()
    painted_so_far = painted
    read_a_book(emma)
    to_home()
    wait_until(function() return painted > painted_so_far and shown() and shown() ~= before end, 20)
    wait(1.5)
    check(shown() and shown() ~= before and painted == painted_so_far + 1, "there is a new picture, drawn once", ("%d drawn"):format(painted - painted_so_far))
    picture("more")

    write("-- a switch")
    before, painted_so_far = shown(), painted
    line(GENRE).callback()
    wait_until(function() return shown() ~= before end, 20)
    wait(1)
    check(shown() ~= before and on_screen(newest()) < 3, "it shows on the card at once", ("%d drawn"):format(painted - painted_so_far))
    picture("genre")

    write("-- the cards that are gone")
    local standing, sizes = upvalue(Card.free, "on_screen"), 0
    for _ in pairs(standing) do sizes = sizes + 1 end
    check(standing[newest()] and sizes == 1, "only the card on the screen is drawn again after reading, not each one there ever was", ("%d of %d"):format(sizes, #built))

    if name == "simpleui" then -- it leaves the height to the card, so there is a switch for a page with little else on it
        write("-- the large chart")
        local store, home = require("infra/sui_store"), top()
        store:saveSetting("simpleui_hs_clock_enabled", true)
        store:saveSetting("simpleui_hs_clock_date", true)
        require("engines/sui_screen_engine").refreshAllLiveImmediate(false)
        wait(1.5)
        local small, _, x, y = newest(), on_screen(newest())
        hold(x + small.w / 2, y + small.h / 2)
        check(top() ~= home and not top().map, "holding the chart opens its settings")
        picture("settings")
        click(Device.screen:getWidth() / 2, Device.screen:getHeight() * 0.233) -- the first line
        wait_until(function() return newest().h ~= small.h and shown() end, 20)
        wait(1.5)
        picture("ticked")
        key("Escape")
        local large, off, _, below = newest(), on_screen(newest())
        check(large.w == small.w and large.h > small.h * 1.4, "and there is a switch that makes it larger", ("%d x %d, then %d x %d"):format(small.w, small.h, large.w, large.h))
        check(off < 3 and home._overflow_warn_key == nil, "the whole chart has room below the clock and the date", ("%.2f %% of the points differ, from %s on"):format(off, tostring(below)))
        picture("large")
    end

    if name == "bookshelf" then -- it has a second place for cards, a menu that is opened and closed
        local Menu, items = require("lib/bookshelf_start_menu"), require("lib/bookshelf_start_menu_model")
        -- The book is still open under the shelf, and the menu closes it first. That writes down its last pages, which are worth a new picture.
        painted_so_far = painted
        require("lib/bookshelf_reader_park").runInFileManager()
        wait_until(function() return painted > painted_so_far end)
        wait(1.5)
        local asked, reload, shelf = 0, Menu._reload, top()
        Menu._reload = function(...) asked = asked + 1; return reload(...) end
        items.save{ { id = "sm_portolan", type = "module", module = "portolan_chart" } }
        local wide = newest().w
        local function in_menu() for i = #built, 1, -1 do if built[i].w ~= wide then return built[i] end end end -- the shelf below it is built again, too
        local function open_menu()
            local old = in_menu()
            shelf:_openStartMenu(true)
            wait_until(function() return in_menu() ~= old end)
            wait(1)
            return in_menu()
        end
        painted_so_far = painted
        local there = open_menu()
        check(not there.painted and painted == painted_so_far, "where fewer than four books have room there is only a name", ("%d x %d, %d drawn"):format(there.w, there.h, painted - painted_so_far))
        check(not standing[there], "which nobody has to draw again")
        picture("start-menu")
        local row = top()._root_rows[1].row.dimen -- the card itself doesn't know its place, see on_screen
        click(row.x + row.w / 2, row.y + row.h / 2)
        wait_until(function() return top().map end)
        check(top().map, "but a tap opens the whole chart")
        key("Escape")
        check(top() == shelf, "and the back key leads back to the shelf")

        require("lib/bookshelf_settings_store").save("start_menu_min_width", 600)
        there = open_menu()
        wait_until(function() return type(in_menu().painted) == "table" end, 20)
        wait(1)
        there = in_menu()
        check(type(there.painted) == "table" and standing[there], "a wide menu shows a chart", ("%d x %d"):format(there.w, there.h))
        picture("wide-menu")
        top():_close(); wait(1)
        check(top() == shelf and not standing[there], "and when it closes, its card is forgotten")
        asked, painted_so_far = 0, painted
        line(GENRE).callback()
        wait_until(function() return painted > painted_so_far end, 20)
        wait(1.5)
        check(painted > painted_so_far and asked == 0, "so a new picture doesn't wake the closed menu", ("%d drawn, %d times asked"):format(painted - painted_so_far, asked))
    end

    write("-- colours, and the night")
    local function count(name) -- red and cyan points on the glass
        picture(name)
        local screen, red, cyan = load_picture(OUT .. "/pictures/" .. name .. ".png"), 0, 0
        local _, _, y1 = on_screen(newest())
        for y = y1 or 0, (y1 or 0) + newest().h - 1 do for x = 0, screen:getWidth() - 1 do
            local c = screen:getPixel(x, y):getColorRGB24()
            if c.r > c.g + 60 then red = red + 1 elseif c.g > c.r + 60 then cyan = cyan + 1 end
        end end
        return red, cyan
    end
    G_reader_settings:makeTrue("color_rendering")
    before = shown()
    UIManager:broadcastEvent(Event:new("ColorRenderingUpdate"))
    wait_until(function() return shown() ~= before end, 20)
    wait(1.5)
    local red, cyan = count("colour")
    check(red > 20 and cyan == 0, "the tents of the weeks are red on a screen with colours", ("%d red points, %d cyan"):format(red, cyan))
    Device.screen:toggleNightMode(); UIManager:broadcastEvent(Event:new("ToggledNightMode")); UIManager:setDirty("all", "full"); wait(1.5)
    red, cyan = count("night")
    check(cyan == 0, "and never cyan at night", ("%d red points, %d cyan"):format(red, cyan))
end

local playing
function Drive:init()
    if playing then return end -- the plugin is made anew each time a book opens or closes, the story goes on
    playing = coroutine.create(stories[os.getenv("DRIVE_STORY") or "chart"])
    local function continue()
        local ok, pause = coroutine.resume(playing)
        if not ok then check(false, "the story broke off", tostring(pause)) end
        if ok and coroutine.status(playing) ~= "dead" then return UIManager:scheduleIn(pause, continue) end
        write(("done, %d failed, %d passed"):format(failed, passed))
        UIManager:quit(0)
    end
    UIManager:scheduleIn(1, continue)
end

return Drive
