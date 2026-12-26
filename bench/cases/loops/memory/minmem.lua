-- train loop
-- running min and max of an array, integers and floats
local t = {}
for i = 1, 1000 do t[i] = (i * 7919) % 1009 - 500 end
local function run(reps)
  local lo, hi, s = math.huge, -math.huge, 0
  for r = 1, reps do
    for i = 1, #t do
      lo = math.min(lo, t[i]); hi = math.max(hi, t[i] + r % 3)
      s = s + t[i]
    end
  end
  return lo .. " " .. hi .. " " .. s
end
print(run(750))
