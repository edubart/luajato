-- train loop
-- small functions that call small functions
local function sq(x) return x * x end
local function dist2(x, y) return sq(x) + sq(y) end
local function run(n) local s = 0.0 for i = 1, n do s = s * 0.5 + dist2(i % 7 * 0.5, i % 5 * 0.25) end return s end
print(run(500000))
