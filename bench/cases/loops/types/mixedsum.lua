-- train loop
-- sums that start as the integer 0 and add floats
local a, b = {}, {}
for i = 1, 300 do a[i] = i * 0.25; b[i] = 1 / i end
local function run(reps)
  local tot = 0
  for r = 1, reps do
    local sxy, sx, sy, sxx = 0, 0, 0, 0
    for i = 1, #a do
      local x, y = a[i], b[i]
      sx = sx + x; sy = sy + y; sxy = sxy + x * y; sxx = sxx + x * x
    end
    tot = tot + (300 * sxy - sx * sy) / (300 * sxx - sx * sx)
  end
  return string.format("%.9f", tot)
end
print(run(3000))
