-- '__newindex' is a Lua function, and what is stored under a key that varies is a table that
-- the region has not made yet
local calls = 0
local mt = {__newindex = function (t, k, v)
  calls = calls + 1
  if calls % 2 == 0 then rawset(t, k, v) end
end}
local function items (t, n) for i = 1, n do t[i % 7 + 1] = {i} end end
local function names (t, n, k) for i = 1, n do t[k .. i % 7] = {x = i, y = t} end end
local s = 0
for r = 1, 40 do
  local t, u = setmetatable({}, mt), setmetatable({}, mt)
  items(t, 50); names(u, 50, "k")
  for k, v in pairs(t) do s = s + v[1] * k end
  for k, v in pairs(u) do s = s + v.x * k:sub(2); assert(v.y == u) end
end
print(s, calls)
