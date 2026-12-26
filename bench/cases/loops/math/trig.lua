-- train loop
-- library math inside a sum
local sin, cos, exp, log = math.sin, math.cos, math.exp, math.log
local function run(n)
  local s, t = 0.0, 0.0
  for i = 1, n do
    local x = i * 0.001
    s = s + sin(x) * cos(x)
    t = t + log(x) - exp(-x) * 0.5
  end
  return string.format("%.6f %.6f", s, t)
end
print(run(200000))
