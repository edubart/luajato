-- A call of a table without '__call' in a function that makes the table and is compiled at its
-- start ('vraises'): an error always, in some turns, and in some calls
local function wrong (n, m, at)
  local f = setmetatable({a = 17}, m)
  local s = 0
  for i = 1, n do
    if i == at then setmetatable(f, nil) end
    s = s + f(i)
  end
  return s
end
local mt = {__call = function (t, x) return t.a + x end}
for i = 1, 300 do wrong(10, mt) end
print(pcall(wrong, 10, nil), pcall(wrong, 10, {}))
local ok = 0
for i = 1, 2000 do
  if pcall(wrong, 10, i % 3 == 0 and mt or nil, i % 5) then ok = ok + 1 end
end
print(ok, wrong(10, mt), pcall(wrong, 10, mt, 7))
