-- train loop
-- integer accumulator that turns to a float in mid-loop, array that changes half way
local a = {}
for i = 1, 2000 do a[i] = (i <= 1000) and i or i + 0.5 end
local function sum(a, n) local s = 0 for i = 1, n do s = s + a[i] * 2 - 1 end return s end
local t = 0
for r = 1, 600 do t = t + sum(a, 2000) end
print(t)
