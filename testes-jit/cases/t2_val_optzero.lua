-- A variable that is 0 or nil, and gets 0 on the way where it is nil: 0 is also the constant
-- that stands for the value of a nil, and so nothing seemed to have changed on that way.
local function int (c, d)
  local x
  if c then x = 0 end
  if x == nil then
    if d then x = 0 end
  end
  return x
end
local function float (c, d)
  local x
  if c then x = 0.0 end
  if x == nil then
    if d then x = 0.0 end
  end
  return x
end
for _, f in ipairs{int, float} do
  local n, sum = 0, 0
  for i = 1, 6000 do
    local x = f(i % 3 == 0, i % 2 == 0)
    if x then n = n + 1; sum = sum + x end
  end
  print(n, sum)
end
