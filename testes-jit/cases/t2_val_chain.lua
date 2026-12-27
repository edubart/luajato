-- tier 2: as t2_val_allturns.lua, where the loop that makes the tables runs in each call and the
-- table before them comes from outside or is made here: a check of the tables without named
-- fields between them fails, and the next version has it right for good
-- decide: compiled 14, rejected 0; entries 25; deopts 8;
local function chain (p, n, reads)
  for i = 1, n do p = setmetatable({}, {__index = p}) end
  local s = 0
  for i = 1, reads do s = s + p.x * i - p.y end
  return s
end
local function always (x, reads)
  local p = {x = x, y = 7}
  for i = 1, 6 do p = setmetatable({}, {__index = p}) end
  local s = 0
  for i = 1, reads do s = s + p.x * i - p.y end
  return s
end
local b = {y = 1, x = 2}
for i = 1, 12 do assert(chain(b, 6, 9) == 81) end
for i = 1, 300 do assert(always(5, 20) == 5 * 210 - 7 * 20) end
print(always(5, 9), always(1.5, 9), pcall(always, nil, 9))
print(always(5, 9), chain(b, 3, 9))
