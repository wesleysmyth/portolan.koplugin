-- lua app.lua INDEX.LUA < SCENE   runs the app for Licorice in front of a made-up reader and tells what it shows, writes and asks. Best with Lua 5.5 made with LUA_32BITS, like the reader's.
-- SCENE: a Lua table with books, all, days (as ctx.reader gives them), files (what lies in Public), keys (events), broken (names of what fails), slow (ms for each question)
local app, scene = arg[1], load("return " .. io.read("a"))()
local broken, now, waiting, dirty, files = scene.broken or {}, 1000, {}, true, scene.files or {}
local function tell(kind, ...) io.write(table.concat({ kind, ... }, "\1"), "\0") end
local function things(list) -- every call has to be a method call, as on the reader
    local out = {}
    for name, f in pairs(list) do out[name] = type(f) ~= "function" and f or function(self, ...) assert(self == out, name .. " wants a colon"); return f(...) end end
    return out
end
local function font(size) return things{ line_height = size * 5 // 4, measure = function(text) return utf8.len(text) * size // 2 end } end
local function answer(name, list) return function(...) now = now + (scene.slow or 1); if broken[name] then error("no " .. name) end; return list(...) end end

local public = things{
    path = "/Public",
    exists = function(name) return files[name] ~= nil end,
    read = function(name, from, long)
        if not files[name] then return nil, "not_found" end
        if broken.read or (long or #files[name]) > 65536 then return nil, "limit_exceeded" end
        return files[name]:sub((from or 0) + 1, (from or 0) + (long or 65536))
    end,
    write = function(name, text) if broken.write then return nil, "io_error" end; files[name] = text; tell("file", name, text); return true end,
}
ctx = things{
    invalidate = function() dirty = true end, after = function(ms, f) assert(type(f) == "function"); waiting[#waiting + 1] = { now + ms, f }; return things{ cancel = function() end } end,
    clock = things{ millis = function() return now end, now = function() return scene.clock or { valid = true, year = 2027, month = 1, day = 20 } end }, budget = things{ extend = function() end },
    fonts = { small = font(20), medium = font(24), large = font(32) },
    device = things{ display = function() return { dark = scene.dark or false } end }, -- then the reader turns the whole screen round
    files = things{ path = "/AppFiles/portolan", folder = function(name) assert(name == "Public"); if broken.folder then return nil, "denied" end; return public end },
    qr = things{ encode = function(text)
        if #text > 1000 then return nil, "limit_exceeded" end
        local version = 1; while #text > (16 * version * version + 128 * version + 64) * 10 // 133 do version = version + 1 end -- roughly how many squares it takes
        local side = 17 + 4 * version + 8
        return things{ text = text, width = side, height = side, release = function() end }
    end },
    reader = not broken.reader and things{
        books = answer("books", function() return scene.books or {} end), all_books = answer("all_books", function() return scene.all or {} end),
        book_days = answer("book_days", function(from, to)
            for _, date in ipairs({ from, to }) do
                local y, m, d = date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$"); y, m, d = tonumber(y), tonumber(m), tonumber(d)
                assert(m >= 1 and m <= 12 and d >= 1 and d <= (m == 2 and (y % 4 == 0 and 29 or 28) or (m == 4 or m == 6 or m == 9 or m == 11) and 30 or 31), date .. " is no day")
            end
            assert(from <= to)
            local got = {}; for _, day in ipairs(scene.days or {}) do if day.date >= from and day.date <= to then got[#got + 1] = day end end
            return got
        end),
    } or nil,
}
local pen = setmetatable({}, { __index = function(_, what) return function(_, x, y, a, b, c, d)
    if what == "text" then tell("text", a) elseif what == "text_box" then tell("text", c); assert(x >= 0 and x + a <= 480 and y + b <= 800)
    elseif what == "image" then local code, left, top, size = x, y, a, b; assert(left >= 0 and left + size.w <= 480 and top + size.h <= 800 and size.w % code.width == 0, "a code that is cut off or blurred"); tell("code", code.text, size.w // code.width, tostring((size.invert or false) == (scene.dark or false))) end
end end })
local slowest = 0
local function call(f, ...) local start = now; local got = f and f(...); slowest = math.max(slowest, now - start); return got end
local function look() if dirty then dirty = false; tell("screen"); call(on_draw, ctx, pen) end end

dofile(app)
call(on_load, ctx); look()
for _ = 1, 5000 do local next = table.remove(waiting, 1); if not next then break end; now = math.max(now, next[1]); call(next[2]) end
assert(#waiting == 0, "it never came to an end"); look()
for _, event in ipairs(scene.keys or {}) do now = now + 400; tell("taken", tostring(call(on_input, ctx, event))); look() end
call(on_leave, ctx)
tell("slowest", slowest)
