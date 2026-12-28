-- train loop
-- weights looked up by name beside float sums
local names = {"mass", "drag", "lift", "area"}
local w = {mass = 1.5, drag = 0.25, lift = 2.0, area = 0.75}
local function run(n)
  local s, t, u = 0.0, 1.0, 0.5
  for i = 1, n do
    local k = names[i % 4 + 1]
    s = s + w[k] * t - u
    t = t * 0.999 + 0.001 * u
    u = u * 0.5 + 0.25 * t + 0.125
  end
  return string.format("%.6f %.6f %.6f", s, t, u)
end
print(run(600000))
