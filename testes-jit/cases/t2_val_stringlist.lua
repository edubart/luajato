-- 'ipairs' over lists of strings, short and long ones mixed, that have a class: their tags are
-- counted ahead 32, then 8 at a time (tm_vrunme).  Lists that end at each place, by nil or by
-- an item of another type
local class = {__index = {}}
local function ends (t)
  local n, l = 0, 0
  for i, v in ipairs(t) do n = n + i; l = l + #v end
  return n, l
end
local function list (n)
  local t = {}
  for i = 1, n do t[i] = i % 3 == 0 and ("x"):rep(50) or "s" .. i end
  return setmetatable(t, class)
end
for i = 1, 200 do ends(list(3)) end
print(ends(list(100)))
local a, b = 0, 0
for n = 100, 1, -1 do
  local t = list(100)
  t[n] = nil
  local x, y = ends(t)
  a, b = a * 3 % 1000003 + x, b * 3 % 1000003 + y
  t[n] = {}  -- (with a length of 0)
  x, y = ends(t)
  a, b = a * 3 % 1000003 + x, b * 3 % 1000003 + y
end
print(a, b)
class.__index[101] = "one more"
print(ends(list(100)))
