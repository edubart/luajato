-- decide: compiled 9, rejected 0;
-- threshold: 57
-- A field of a table that the region makes: what the example has there is what the table was
-- made with, and after an instruction as in tier 1 (OP_CLOSURE) that is all that is known of it.
-- Its type is that of what the region stores in fields of this name ('vstoredty')
local function swap (n)
  local a = {f = function (x) return x + 1 end}
  local f = function (x) return x - 1 end
  local s = 0
  for i = 1, n do
    if i % 100 == 0 then a.f, f = f, a.f end
    s = s + a.f(i)
  end
  return s
end
for i = 1, 400 do swap(300) end
print(swap(300))
