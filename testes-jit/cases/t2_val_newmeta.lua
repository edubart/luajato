-- A table made in a loop is the metatable of another one made there: a load of that gives back
-- what was stored, whose example is more than a table (vexis)
local M = {}; M.__index = M
local function n(x) return type(x) == "table" and (x.v or 1) or x or 0 end
local function f(k, m)
  local s = 0
  for k = k, k + 40 do
    local a = {v = k + 1}
    local b = setmetatable({v = k + 2, q = a}, M)
    a[1] = b
    setmetatable(a, b)
    s = s + n(b.z) + n((a.q or a[1] or a).y)
    s = (s + n(a.v) + n(getmetatable(a)) * 7 + n(a.z) * 3 + n(b.v) + n(getmetatable(b)) * 7) % 65536
  end
  return s
end
local t = 0
for i = 1, 300 do t = t + f(i) end
print(t)
