-- train 55 loop
-- best score so far: integers and halves mixed
local v = {}
for i = 1, 500 do local x = i * 7919 % 1013; v[i] = x % 2 == 0 and x // 2 or x / 2 end
local function run(reps)
  local tot = 0.0
  for r = 1, reps do
    local best = 0
    for i = 1, 500 do
      local x = v[i]
      if x > best then best = x end
      tot = tot + best * 0.5
    end
  end
  return string.format("%.3f", tot)
end
print(run(1500))
