-- tier 2: tables that a loop makes, each inheriting from the one of the turn before, are read
-- after it: the field comes from as many tables away as the loop has turns, not one.  Chains
-- of other lengths, fields on the way, and objects of other kinds between them come later
-- decide: compiled 31, rejected 0; entries 308; deopts 22;
local function deep (n, reads, at, base)
  local p = base
  for i = 1, n do
    p = setmetatable({}, {__index = p})
    if i == at then p.x = 100 end
  end
  local s = 0
  for i = 1, reads do s = s + p.x * i - p.y end
  return s, p.z
end

local base = {x = 5, y = 7}
for i = 1, 100 do assert(deep(6, 20, 0, base) == 5 * 210 - 7 * 20) end
for n = 1, 20 do print(n, deep(n, 9, 0, base)) end
for at = 1, 6 do print(at, deep(6, 9, at, base)) end
for _, b in ipairs {{y = 1, x = 2}, {x = 1.5, y = 2, z = 3}, setmetatable({y = 4}, {__index = base}),
                    setmetatable({}, {__index = function (t, k) return k == "x" and 11 or 3 end})} do
  for i = 1, 12 do deep(6, 9, 0, b) end
  print(deep(6, 9, 0, b))
end
print(pcall(deep, 6, 9, 0, {x = 1}))
print(deep(6, 9, 0, base))
