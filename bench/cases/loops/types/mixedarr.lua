-- train 55 loop
-- items of both kinds, at random, and a rare nil
local a, x = {}, 7
for i = 1, 3000 do x = (x * 1103515245 + 12345) % 2147483648; a[i] = (x // 65536) % 2 == 0 and i or i * 0.25 end
local function f(a, n) local s, m = 0.0, 0 for i = 1, n do local v = a[i] if v > m then m = v end s = s + v * 0.5 end return s, m end
local t = 0
for r = 1, 400 do local s, m = f(a, 3000) t = t + s + m end
print(t)
