-- train loop
-- a kernel whose input type changes for good after a while
local function dot(a, b, n) local s = 0 for i = 1, n do s = s + a[i] * b[i] end return s end
local a, b, c = {}, {}, {}
for i = 1, 300 do a[i], b[i], c[i] = i, 301 - i, i / 3 end
local t = 0
for r = 1, 3000 do t = t + dot(a, b, 300) % 7 end
for r = 1, 5000 do t = t + dot(a, c, 300) % 7 end
print(string.format("%.3f", t))
