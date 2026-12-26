-- train loop
-- constants in a module table, read through an upvalue
local C = {k = 0.25, damp = 0.9999999, lim = 100.0, n = 6}
local function run(reps)
  local x, v, hits = 1.0, 0.0, 0
  for i = 1, reps do
    v = (v - C.k * x * 0.01) * C.damp
    x = x + v * 0.01
    if x < 0 then hits = hits + C.n end
  end
  return string.format("%.9f %d", x, hits)
end
print(run(1000000))
