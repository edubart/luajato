-- train 55 loop
-- one numeric function, several arrays; which of them hold integers and
-- which hold floats differs from call to call
local N = 200
local function mk(f) local t = {} for i = 1, N do t[i] = f and (i % 17) * 0.25 or i % 17 end return t end
local I, F = {}, {}
for k = 1, 5 do I[k], F[k] = mk(false), mk(true) end
local function mix(a, b, c, d, e, n)
  local s, t = 0.0, 0.0
  for i = 1, n do
    s = s + a[i] * b[i] - c[i] * 0.5
    t = t + d[i] * e[i] + a[i] * 0.25 - b[i] * c[i]
  end
  return s + t
end
local r, x = 0.0, 12345
for k = 1, 3000 do
  x = (x * 1103515245 + 12345) % 2147483648
  local m = (x // 65536) % 8                    -- mostly floats, one or two not
  local a = m == 0 and I[1] or F[1]
  local b = m == 1 and I[2] or F[2]
  local c = m == 2 and I[3] or F[3]
  local d = m == 3 and I[4] or F[4]
  local e = m == 4 and I[5] or F[5]
  r = r + mix(a, b, c, d, e, N) * 1e-3
end
print(string.format("%.6f", r))
