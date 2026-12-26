-- train bits loop
-- piecewise weights read back several times per turn
local function run(n)
  local s, t, u = 0.0, 0.0, 1.0
  for i = 1, n do
    local w = 0
    if i & 1 == 0 then w = u * 0.5 end
    s = s + w; t = t + w * u; u = 1.0 + (w - t) * 1e-9
  end
  return string.format("%.6f %.6f %.6f", s, t, u)
end
print(run(750000))
