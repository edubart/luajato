-- train loop
-- points as {x, y, z} arrays: rows fetched from a table
local P = {}
for i = 1, 200 do P[i] = {i * 0.1, i * 0.2 - 3, 7 - i * 0.05} end
local function run(reps)
  local e = 0.0
  for r = 1, reps do
    for i = 1, #P - 1 do
      local p, q = P[i], P[i + 1]
      local dx, dy, dz = p[1] - q[1], p[2] - q[2], p[3] - q[3]
      e = e + (dx * dx + dy * dy + dz * dz) ^ 0.5
    end
  end
  return string.format("%.6f", e)
end
print(run(3000))
