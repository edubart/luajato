-- train loop
-- objects stored in objects beside sums
local P = {} for i = 1, 100 do P[i] = {next = false, best = false, w = i * 0.5} end
local function run(reps) local s, n = 0.0, 0
  for r = 1, reps do local prev = P[100]
    for i = 1, 100 do local p = P[i] s = s + p.w; n = n + i; prev.next = p; p.best = prev.best; prev = p end end
  return s + n end
print(run(5000))
