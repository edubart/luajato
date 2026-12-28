-- A CALL that finds two functions, where the variable called has values of several types: the way
-- that comes back for the second one has to find it as a function, not as a value of any type
local floor, sqrt, abs = math.floor, math.sqrt, math.abs
local function twice (x) return x * 2 end
local fns = {floor, sqrt, abs, twice, math.ceil, floor}
local F = floor
local function sum (x, n)
  local r = 0
  for i = 1, n do r = r + F(x + i) end
  return r
end
for it = 1, 60 do
  local s = 0
  for k = 0, 11 do
    F = (k % 4 == 3) and fns[(it + k) % #fns + 1] or (k % 2 == 0) and sqrt or abs
    s = s + sum(0.5, 5)
  end
  if it % 10 == 0 then print(it, string.format("%.6f", s)) end
end
