-- Runs the tests of the drawing core. Needs only LuaJIT: luajit test/run.lua [name of one file]
package.path = "./?.lua;" .. package.path

local passed, failed = 0, {}

local T = {}

function T.test(name, body)
    local ok, err = xpcall(body, debug.traceback)
    if ok then passed = passed + 1 else failed[#failed + 1] = name .. "\n    " .. tostring(err) end
end

function T.equal(got, want, what)
    if got ~= want then
        error(("%s: got %s, want %s"):format(what or "value", tostring(got), tostring(want)), 2)
    end
end

function T.ok(value, what) if not value then error(what or "expected something true", 2) end end

local files = { "title", "isle", "ink", "red", "png", "layout", "logbook", "voyage", "kinds", "emblems", "chart" }
for _, name in ipairs(arg[1] and { arg[1] } or files) do
    local chunk, err = loadfile("test/" .. name .. "_test.lua")
    if chunk then chunk(T) else failed[#failed + 1] = err end
end

for _, f in ipairs(failed) do io.write("FAIL ", f, "\n") end
io.write(("%d passed, %d failed\n"):format(passed, #failed))
os.exit(#failed == 0 and 0 or 1)
