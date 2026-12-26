-- train loop
-- records from three arrays combined with float sums
local A, B, C = {}, {}, {}
for i = 1, 200 do
  A[i] = {x = i * 0.5, m = 2}; B[i] = {y = 3 - i * 0.25}; C[i] = {z = i % 7}
end
local function run(reps)
  local s, n = 0.0, 0
  for r = 1, reps do
    for i = 1, 200 do
      local a, b, c = A[i], B[i], C[i]
      s = s + a.x * b.y
      n = n + c.z * a.m + r
    end
  end
  return s .. " " .. n
end
print(run(2500))
