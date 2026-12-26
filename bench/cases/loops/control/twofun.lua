-- train 55 loop
-- two local functions called in turn, one loop with a table built in it
local function sq(x) return x * x end
local function lerp(a, b, t) return a + (b - a) * t end
local function run(n) local s, t = 0.0, 0
  for i = 1, n do s = lerp(s, sq(i % 10), 0.25); t = t + sq(i & 7) end return s + t end
local function rows(n) local s = 0.0
  for i = 1, n do local r = {i} for k = 1, 6 do s = s + sq(k) * 0.5 end s = s + r[1] end return s end
print(run(500000) .. " " .. rows(15000))
