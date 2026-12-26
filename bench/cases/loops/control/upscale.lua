-- train loop
-- a small function with constants in upvalues, called in a sum
local scale, off = 0.5, 3
local function conv(x) return x * scale + off end
local function run(n) local s = 0.0 for i = 1, n do s = s + conv(i) * 0.5 end return s end
print(run(1000000))
