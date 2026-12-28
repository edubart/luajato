-- train loop
-- prefix sums and a moving average, the length read in the loop
local t, u = {}, {}
for i = 1, 500 do t[i] = i * 0.5; u[i] = 0.0 end
local function run(t, u, reps)
  local acc = 0.0
  for r = 1, reps do
    local i, s = 1, 0.0
    while i <= #t do
      s = s + t[i]
      u[i] = s / #t
      i = i + 1
    end
    acc = acc + u[#u] * 0.5
  end
  return acc
end
print(run(t, u, 1500))
