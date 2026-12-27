-- Runs long work in short pieces, so the reader can turn a page in between.
local UIManager = require("ui/uimanager")
local logger = require("logger")
local time = require("ui/time")

local Quietly = {}

local PIECE, REST = time.ms(60), 0.05 -- work this long, then leave the device to its reader for a moment
local running = {} -- by name: true, or the work that was asked for meanwhile

-- work(pause) has to call pause() often, and pause(true) before a step that takes long and can't be interrupted.
-- Only one work of the same name runs at a time. What is asked for meanwhile comes afterwards, once.
function Quietly.run(name, work)
    if running[name] then running[name] = work; return end
    local started
    local thread = coroutine.create(function()
        work(function(now) if now or time.now() - started > PIECE then coroutine.yield() end end)
    end)
    local function continue()
        started = time.now()
        local ok, err = coroutine.resume(thread)
        if not ok then logger.warn("Portolan:", name, "stopped:", err) end
        if ok and coroutine.status(thread) ~= "dead" then return UIManager:scheduleIn(REST, continue) end
        local again = running[name]
        running[name] = nil
        if again ~= true then Quietly.run(name, again) end
    end
    running[name] = true
    UIManager:scheduleIn(REST, continue)
end

return Quietly
