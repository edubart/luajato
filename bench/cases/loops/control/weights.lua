-- train loop
-- a weight that is an integer on one path and a float on the other
local function run(n)
  local s, t = 0.0, 0.0
  for i = 1, n do
    local w
    if i % 3 == 0 then w = 2 elseif i % 3 == 1 then w = 0.5 else w = 1 end
    s = s + w * 1.5
    t = t + (s - w) * w * 0.001
  end
  return string.format("%.6f %.6f", s, t)
end
print(run(600000))
