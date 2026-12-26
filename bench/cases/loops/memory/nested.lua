-- train loop
-- an accumulator that starts as 0 and sums floats across nested loops
local g = {} for i = 1, 40 do g[i] = {} for j = 1, 8 do g[i][j] = i * 0.5 + j end end
local function run(reps) local tot = 0
  for r = 1, reps do local s = 0
    for i = 1, 40 do local m = 0 for j = 1, 8 do m = m + g[i][j] end s = s + m * 0.125 if s > 1000 then s = 0 end end
    tot = tot + s end return tot end
print(run(2000))
