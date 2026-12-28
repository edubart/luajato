-- train bits loop
-- flags that are integers in some records and floats in others
local f = {}
for i = 1, 256 do f[i] = i % 4 == 0 and i * 1.0 or i end
local function run(reps)
  local s, x, y = 0, 1.0, 0.5
  for r = 1, reps do
    for i = 1, 256 do
      s = s + (f[i] & 7)
      x = x * 0.5 + y * 0.25 + f[i] * 0.125; y = y * 0.25 + x * 0.5
    end
  end
  assert(x > 0 and x < 256 and y > 0 and y < 256)
  return s .. " " .. string.format("%.6f %.6f", x, y)
end
print(run(2000))
