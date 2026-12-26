-- Repeatable chance. math.random differs between builds, and a book must keep its island for ever.
local bit = require("bit")
local ffi = require("ffi")
local band, bxor, lshift, rshift, tobit = bit.band, bit.bxor, bit.lshift, bit.rshift, bit.tobit
local floor = math.floor

local Dice = {}

function Dice.hash(text)
    local h = 5381
    for i = 1, #text do h = tobit(bxor(lshift(h, 5) + h, text:byte(i))) end
    return h
end

-- Returns a function that gives numbers from 0 up to, but not including, 1.
function Dice.new(seed)
    local s = seed ~= 0 and seed or 1
    local function roll()
        s = bxor(s, lshift(s, 13)); s = bxor(s, rshift(s, 17)); s = bxor(s, lshift(s, 5))
        return s % 4294967296 / 4294967296
    end
    for _ = 1, 8 do roll() end -- similar titles have similar seeds: stir until that is forgotten
    return roll
end

-- A smooth random landscape between 0 and 1, repeating every 32 steps.
function Dice.noise(roll)
    local grid = ffi.new("double[1024]")
    for i = 0, 1023 do grid[i] = roll() end
    return function(x, y)
        local ix, iy = floor(x), floor(y)
        local fx, fy = x - ix, y - iy
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        local left, right, up, down = band(ix, 31), band(ix + 1, 31), band(iy, 31) * 32, band(iy + 1, 31) * 32
        local a, b, c, d = grid[up + left], grid[up + right], grid[down + left], grid[down + right]
        return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy
    end
end

return Dice
