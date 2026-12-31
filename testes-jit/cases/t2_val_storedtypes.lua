-- Fields of a table that the region makes, whose type is guessed from what the region stores in
-- fields of this name ('vstoredty'), where that is wrong.
-- Another table has a nil there.
local function other (n, x)
  local a, b = {x = false}, {x = false}
  local f = function () return a, b end
  a.x = n; b.x = nil
  local s = 0
  for i = 1, n do
    if b.x == nil then s = s + a.x end
    if i == n then b.x = x end
  end
  return s, f
end
-- and one that has several types
local function several (n)
  local a = {x = 1}
  local f = function () return a.x end
  local s = 0
  for i = 1, n do
    a.x = i % 3 == 0 and "7" or i % 3 == 1 and i or i + 0.5
    s = s + f() + a.x
  end
  a.x = nil
  return s, a.x, f()
end
for i = 1, 400 do other(50, i % 2 == 0 and i or "x") end
print((other(50, 1)))
for i = 1, 400 do several(50) end
print(several(50))
