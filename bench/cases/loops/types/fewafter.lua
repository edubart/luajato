-- train 55 loop
-- as 'oneafter', but only three of the arrays change (and are read twice)
local N = 300
local A = {}
for k = 1, 8 do A[k] = {} for i = 1, N do A[k][i] = (i * k) % 11 + (k > 3 and 0.5 or 0) end end
A[1][1] = 3; for k = 1, 3 do for i = 1, N do A[k][i] = (i * k) % 11 end end
local function run(a, b, c, d, e, f, g, h, n)
  local s, t = 0.0, 0.0
  for i = 1, n do
    local x, y = a[i] * 0.5 + b[i] * 0.25, c[i] * 0.125 - d[i] * 0.5
    local z, w = e[i] * 0.75 - f[i] * 0.5, g[i] * 0.25 + h[i] * 0.375
    s = s + x * y - z * w
    t = t + x * z + y * w
  end
  return s - t
end
local t = 0.0
for r = 1, 3000 do
  if r % 6 == 0 and r <= 18 then
    local v = A[r // 6]
    for i = 1, N do v[i] = v[i] + 0.125 end
  end
  t = t + run(A[1], A[2], A[3], A[4], A[5], A[6], A[7], A[8], N) * 1e-6
end
print(string.format("%.6f", t))
