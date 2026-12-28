-- train 55 loop
-- a function called with integers and floats in turn
local function poly(x, n) local s = x for i = 1, n do s = s * 3 - x + i if s > 100000 then s = s - 100000 end end return s end
local t = 0
for r = 1, 15000 do t = t + poly(r % 7, 40) % 1000 + poly(r % 5 + 0.5, 40) % 1000 end
print(string.format("%.3f", t))
