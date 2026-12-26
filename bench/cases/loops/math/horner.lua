-- train loop
-- polynomial with coefficients in a table, degree from #c
local c = {1.5, -2.25, 0.5, 3.0, -0.125, 0.75}
local function poly(x)
  local s = c[#c]
  for i = #c - 1, 1, -1 do s = s * x + c[i] end
  return s
end
local function run(n)
  local s = 0.0
  for i = 1, n do s = s + poly(i / n) end
  return string.format("%.8f", s)
end
print(run(150000))
