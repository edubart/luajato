-- A table that is not made: on one way a field gets nil and keeps its place, on the other an
-- item comes late, for which all fields get their places anew (t2.obj.emptied).  The order
-- depends on the hash seed: several names, each compared with a copy that is not compiled.
local names = {"a", "b", "d", "x", "key", "left", "right", "up"}
local src = [[return function (c, v)
  local t = {%s = 1, %s = 2, %s = 3}
  if c then t.%s = nil else t[5] = v; return t[5] + t.%s end
  return t
end]]
-- the same where the late one is a name, in a table that has items
local src2 = [[return function (c, v)
  local t = {1, 2, %s = 1, %s = 2}
  if c then t.%s = nil end
  t.%s = v
  return t
end]]
local function order (t)
  local s = {}
  for k in pairs(t) do s[#s + 1] = k end
  return table.concat(s, " ")
end
local bad, n = 0, #names
for i = 1, n do
  for j = 1, n - 1 do
    local a, b, d = names[i], names[(i + j - 1) % n + 1], names[(i + j % (n - 1)) % n + 1]
    local code = src:format(a, b, d, a, b)
    local f, want = load(code)(), order(load(code)()(true, 1))
    for k = 1, 150 do f(k % 3 == 0, k) end
    if order(f(true, 1)) ~= want then bad = bad + 1 end
    code = src2:format(a, b, a, d)
    f, want = load(code)(), order(load(code)()(true, 1))
    for k = 1, 60 do f(k % 3 == 0, k) end
    if order(f(true, 1)) ~= want then bad = bad + 1 end
  end
end
print(bad)
