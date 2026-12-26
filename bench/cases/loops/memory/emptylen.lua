-- train loop
-- buckets, some of them empty: #b beside sums
local B = {}
for i = 1, 128 do B[i] = {} for k = 1, i % 5 do B[i][k] = k * 0.5 end end
local function run(reps)
  local n, s = 0, 0.0
  for r = 1, reps do
    for i = 1, 128 do
      local b = B[i]
      local m = #b
      n = n + m
      if m > 0 then s = s + b[m] * 0.5 end
    end
  end
  return n .. " " .. s
end
print(run(3000))
