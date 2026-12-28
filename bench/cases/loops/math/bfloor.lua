-- train loop
-- grid cells: floor and ceil of values from a table
local floor, ceil = math.floor, math.ceil
local p = {}
for i = 1, 512 do p[i] = (i * 37 % 101) * 0.3 end
local function run(reps)
  local c, s = 0, 0.0
  for r = 1, reps do
    for i = 1, 512 do
      local x = p[i] + r * 0.001
      local a, b = floor(x), ceil(x)
      c = c + a * 3 + b
      s = s + (x - a)
    end
  end
  return c .. " " .. string.format("%.4f", s)
end
print(run(1000))
