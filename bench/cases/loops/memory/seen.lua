-- train loop
-- a set of integers that are far apart: new keys go to the hash part
local function run(reps)
  local s = 0
  for r = 1, reps do
    local seen = {}
    for i = 1, 2000 do
      local k = (i * 7919) % 10007 * 3
      if not seen[k] then seen[k] = i; s = s + 1 end
    end
  end
  return s
end
print(run(75))
