-- train 55 loop
-- bit operations on numbers that are integral floats (from a division)
local function run(n)
  local s, c = 0, 0.0
  for i = 1, n do
    local q = (i - i % 2) / 2
    s = s + (q & 15) + (q >> 3)
    c = c * 0.5 + q
  end
  return s .. " " .. c
end
print(run(400000))
