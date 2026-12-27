-- tier 2: as t2_val_allturns.lua, with a loop that always has turns, in a function that is
-- compiled as a part of its caller: what is read after the loop is a new table, no other way
-- leads there, and it keeps its own example
local function deep (x, reads)
  local p = {x = x, y = 7}
  for i = 1, 6 do p = setmetatable({}, {__index = p}) end
  local s = 0
  for i = 1, reads do s = s + p.x * i - p.y end
  return s
end

for i = 1, 300 do assert(deep(5, 20) == 5 * 210 - 7 * 20) end
print(deep(5, 9), deep(1.5, 9), pcall(deep, nil, 9))
print(deep(5, 9))
