-- A table with items, not made in the loop, gets a name or an item that its constructor has no
-- place for: the exit that makes it adds these keys one by one.  Results are right if such a
-- region is refused, too, but the loops then stay in tier 1 (t2.obj.bareitem)
-- threshold: 64
-- decide: compiled 2, rejected 0;
local function keys (o)
  local s = {}
  for k, v in next, o do s[#s + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(s)
  return table.concat(s, " ")
end
local function name (n)
  local o
  for i = 1, n do o = {i, 2, a = i}; o.b = i end
  return o
end
local function item (n)
  local o
  for i = 1, n do o = {a = i}; o[7] = i end
  return o
end
for _, f in ipairs{name, item} do
  for _ = 1, 20 do f(50) end
  print(keys(f(100)))
end
