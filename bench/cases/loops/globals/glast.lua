-- train 55 loop
-- index used in float and integer sums; one write per turn to a global
last = 0
local function run(n)
  local s, t = 0.0, 0
  for i = 1, n do
    s = s + i * 0.5 - (i + 1) * 0.25
    t = t + i * i % 11 + (i ~ t) % 5
    last = i
    s = s - i * 0.125
    t = t + (i & 3) * i
  end
  return s .. " " .. t
end
print(run(500000))
