-- train 55 loop
-- objects whose fields change from integer to float one after the other
local O = {}
for i = 1, 100 do O[i] = {a = i % 7, b = i % 5, c = i % 3, d = 1, e = 2, g = 3} end
local names = {"a", "b", "c", "d", "e", "g"}
local function run(O, n)
  local s = 0.0
  for i = 1, n do
    local o = O[i]
    local x = o.a * 0.5 + o.b * 0.25
    local y = o.c * 0.125 - o.d * 0.5
    local z = o.e * 0.75 + o.g * 0.5
    s = s + x * y + y * z - x * z
    s = s * 0.999
  end
  return s
end
local t = 0.0
for r = 1, 7500 do
  if r % 300 == 0 and r <= 1800 then
    local k = names[r // 300]
    for i = 1, 100 do O[i][k] = O[i][k] + 0.25 end
  end
  t = t + run(O, 100) * 1e-3
end
print(string.format("%.6f", t))
