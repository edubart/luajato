-- '__newindex' is a Lua function, and what is stored under a key that varies is a table that
-- the region has not made yet; that table, or the key, may be in the one that gets it
local calls = 0
local mt = {__newindex = function (t, k, v)
  calls = calls + 1
  if calls % 2 == 0 then rawset(t, k, v) end
end}
local all = {__newindex = function (t, k, v) calls = calls + 1; rawset(t, k, v) end}
local function items (t, n) for i = 1, n do t[i % 7 + 1] = {i} end end
local function names (t, n, k) for i = 1, n do t[k .. i % 7] = {x = i, y = t} end end
local F = {
  function (n)  -- the table itself
    local s = 0
    for i = 1, n do
      local t = setmetatable({}, all)
      t[i % 3 + 1] = t; t[i % 2 + 1] = t
      if t[1] == t then s = s + 1 end
    end
    return s
  end,
  function (n)  -- one that it holds
    local s = 0
    for i = 1, n do
      local x = {v = i}
      local t = setmetatable({a = x}, all)
      t[i % 3 + 1] = x; t[i % 2 + 1] = x
      if t[1] == x then s = s + t.a.v end
    end
    return s
  end,
  function (n)  -- the key is held, or the value is the key or holds it
    local s = 0
    for i = 1, n do
      local x = {v = i}
      local y, t = {x = x}, setmetatable({a = x}, all)
      t[x] = y; t[x] = x; t[y] = x; t[t] = y; t[y] = t
      assert(t[x] == x and t[y] == t and t[t] == y and t.a == x)
      s = s + t[t].x.v
    end
    return s
  end,
  function (n)  -- only the key is a new table
    local s = 0
    for i = 1, n do
      local x = {v = i}
      local t = setmetatable({}, all)
      t[x] = x; t[x] = i
      s = s + t[x]
    end
    return s
  end
}
local s = 0
for r = 1, 40 do
  local t, u = setmetatable({}, mt), setmetatable({}, mt)
  items(t, 50); names(u, 50, "k")
  for k, v in pairs(t) do s = s + v[1] * k end
  for k, v in pairs(u) do s = s + v.x * k:sub(2); assert(v.y == u) end
  for j = 1, #F do s = s + F[j](60) end
end
print(s, calls)
