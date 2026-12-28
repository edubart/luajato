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

-- one variable has two fields that may be nil, one after the other: where the ways meet, one
-- way knows that the first is nil, the other that the second is a table
local function other (list, m)
  local s = 0
  for i = 1, m do
    local o = list[i]
    local c = o.a
    if c then
      c = o.b
      if not c then goto next end
    end
    s = s * 2 % 1000
    if c then s = s + c.x else s = s + 1 end
    ::next::
  end
  return s
end
local e, f = {x = 10}, {x = 100}
local L = {}
for i = 1, 40 do L[i] = {k = i, a = i % 2 == 0 and e or nil, b = i % 3 ~= 0 and f or nil} end
for i = 1, 60 do other(L, 40) end
print(other(L, 40), other(L, 7))
