-- decide: rejected 0;
-- threshold: 57
-- A function makes a table with a '__call' and calls it: as its region is compiled at its start,
-- no metatable of that table is known.  A call without one raises an error, so that it has none
-- is a guess, and no reason to refuse the region ('vraises')
local function callable (n)
  local f = setmetatable({a = 17}, {__call = function (t, x) return t.a * x + 1 end})
  local s = 0
  for i = 1, n do s = s + f(i) end
  return s
end
local s
for i = 1, 3000 do assert(pcall(callable, 100)); s = callable(100) end
print(s)
