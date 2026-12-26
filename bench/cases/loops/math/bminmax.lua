-- train loop
-- bounding box of points, math.min and max as locals
local min, max = math.min, math.max
local xs, ys = {}, {}
for i = 1, 700 do xs[i] = (i * 73 % 311) * 0.5; ys[i] = (i * 91 % 277) * 0.25 end
local function run(reps)
  local area = 0.0
  for r = 1, reps do
    local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
    for i = 1, 700 do
      local x, y = xs[i], ys[i]
      x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
    end
    area = area + (x1 - x0) * (y1 - y0)
  end
  return string.format("%.4f", area)
end
print(run(1000))
