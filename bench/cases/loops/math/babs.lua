-- train loop
-- error norms with abs and sqrt, called through the library table
local a, b = {}, {}
for i = 1, 600 do a[i] = i * 0.5; b[i] = (i * 17 % 59) * 1.25 end
local function run(reps)
  local s = 0.0
  for r = 1, reps do
    local m, q = 0.0, 0.0
    for i = 1, 600 do
      local d = math.abs(a[i] - b[i])
      if d > m then m = d end
      q = q + math.sqrt(d)
    end
    s = s + m + q
  end
  return string.format("%.4f", s)
end
print(run(1000))
