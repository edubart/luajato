-- train bits loop
-- five live integers, an array sum and a global counter
count = 0
local a = {}
for i = 1, 256 do a[i] = i * 3 % 17 end
local function run(reps)
  local p, q, r, s = 1, 2, 3, 0
  for k = 1, reps do
    for i = 1, 256 do
      p = p + i; q = q ~ (p + i); r = r + q % 7 * i; s = s + a[i] * i
      count = count + 1
      s = s + (r & i)
    end
    p = p % 1000; r = r % 1009
  end
  return p + q + r + s
end
print(run(2000) .. " " .. count)
