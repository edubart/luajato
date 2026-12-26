-- train 55 loop
-- one of many arrays has items of both kinds; the rest change once for good
local N = 300
local a, b, c, d, e, g = {}, {}, {}, {}, {}, {}
for i = 1, N do a[i], b[i], c[i], d[i], e[i], g[i] = i, 1, 2, 3, 4, i % 3 == 0 and i or i + 0.5 end
local function run(n)
  local s = 0.0
  for i = 1, n do
    local x = a[i] * b[i] + c[i] * d[i] - e[i]
    s = s + x * g[i] * 1e-3
    x = x * b[i] - c[i] * 0.5 + d[i] * e[i]
    s = s - x * 1e-3
  end
  return s
end
local t = 0.0
local arrs = {a, b, c, d, e}
for r = 1, 2500 do
  if r % 20 == 0 and r <= 100 then local v = arrs[r // 20] for i = 1, N do v[i] = v[i] + 0.125 end end
  t = t + run(N)
end
print(string.format("%.6f", t))
