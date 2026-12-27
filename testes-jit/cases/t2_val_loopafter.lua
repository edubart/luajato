-- a loop without a counter right behind the call of an inlined function whose own loop is
-- given up (its second turn finds another kind of table): it is opened all the same
local function last (t)
  local r = {}
  for k in pairs(t) do r = {k} end
  return r
end

local function with_repeat (i)
  local j, s = 0, 0
  local x = last(i % 2 == 0 and {1, 2} or {x = 1})
  repeat s = s + j; j = j + 1 until j > i % 5
  return s + #x
end

local function with_while (i)
  local j, s = 0, 0
  local x = last(i % 2 == 0 and {1, 2} or {x = 1})
  while j < i % 5 do s = s + j; j = j + 1 end
  return s + #x
end

local a, b = 0, 0
for i = 1, 3000 do a = a + with_while(i) end
for i = 1, 3000 do b = b + with_repeat(i) end
print(a, b)
