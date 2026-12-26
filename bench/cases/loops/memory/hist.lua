-- train loop
-- counts by word beside sums
local W = {} for i = 1, 200 do W[i] = "w" .. i % 17 end
local function run(reps) local c, s, t = {}, 0.0, 0
  for i = 0, 16 do c["w" .. i] = 0 end
  for r = 1, reps do for i = 1, 200 do local w = W[i] c[w] = c[w] + 1 s = s + i * 0.5 t = t + i % 7 end end
  return c.w3 .. " " .. s .. " " .. t end
print(run(1500))
