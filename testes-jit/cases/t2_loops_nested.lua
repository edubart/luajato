-- decide: rejected 0;
-- decide: deopts 0;
-- a 'while' or 'repeat' as the first statement of a 'for': both loops begin at one instruction
local roman = {1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1}
local function digits (n)
  local s = 0
  for _, r in ipairs(roman) do
    while n >= r do s = s + 1; n = n - r end
  end
  return s
end
local function first (n)
  local s, x = 0, 0
  for i = 1, n do
    while x < i * 7 do x = x + 3; s = s + x end
    x = x - 20
  end
  for i = 1.0, n do
    repeat x = x + 3; s = s + x until x > i
    x = x - 9
  end
  return s
end
local all = 0
for i = 1, 400 do all = all + digits(i) end
print(all, first(300))
