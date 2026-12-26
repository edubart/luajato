-- train bits loop
-- three bit steps on an integral float, float sums in registers
local function run(n)
  local x, y, z, s = 1.0, 0.5, 0.25, 0
  for i = 1, n do
    local q = i * 1.0
    s = s + (q & 15) + (q ~ i) + (q | 1) % 3
    x = x * 0.5 + y; y = y * 0.25 + z; z = z * 0.5 + 0.125
  end
  return s .. " " .. string.format("%.6f %.6f %.6f", x, y, z)
end
print(run(400000))

-- Types that change while the program runs, or differ from call to call: a
-- check fails and another version of the region goes on
