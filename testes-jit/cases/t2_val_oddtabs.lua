-- items and fields read and stored in forms that other cases do not have: indices that run
-- backwards or beyond the array, values of other types in the way, places far away
local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(...) end
  print(name, r)
end
local function list (n, f) local t = {}; for i = 1, n do t[i] = f and f(i) or i end return t end

-- n - i, n + i, i - n, with what lies outside of the array
local function half (i) return i + 0.5 end
for _, make in ipairs{list, function (n) return list(n, half) end} do
  local t = make(20); t[0] = 1000; t[-1] = 2000; t[-2] = 3000; t[25] = 77
  local function each (f)
    return function (n, m)
      local s = 0
      for j = 1, 3 do s = s + f(n, m) end
      return s
    end
  end
  local down = each(function (n, m)
    local s = 0
    for i = 1, m do s = s + (t[n - i] or 100000) end
    return s
  end)
  local up = each(function (n, m)
    local s = 0
    for i = 1, m do s = s + (t[n + i] or 100000) end
    return s
  end)
  local back = each(function (n, m)
    local s = 0
    for i = m, 1, -1 do s = s + (t[i - n] or 100000) + (t[i] or 10000) end
    return s
  end)
  for k, f in ipairs{down, up, back} do
    run(k .. " inside", f, 10, 9)
    run(k .. " to 0", f, 10, 10)
    run(k .. " outside", f, 12, 14)
    run(k .. " far", f, -2, 3)
  end
end
-- a loop that ends early does not come to the items that are not there
run("early", function (t, n)
  local s = 0
  for i = 1, n do
    local v = t[i]
    if v == nil then break end
    s = s + v
  end
  for i = 1, n do s = s + t[i]; if i == 7 then break end end
  return s
end, list(9), 1000)
run("far", function (t, n)
  local s = 0
  for i = 1, n do
    t[i + 0x10000000] = i; s = s + t[i + 0x10000000] + (t[i - 0x10000000] or 1)
    t[i + 0x10000000] = nil
  end
  return s
end, {}, 20)

-- stores backwards, and of nil among values
run("reverse", function (n)
  local t = {}
  for i = 1, n do t[n + 1 - i] = i end
  local u = list(n)
  for i = 1, n do u[n - i] = u[n + 1 - i] end
  for i = 1, n, 3 do u[i] = nil end
  local s = 0
  for i = 0, n do s = s * 3 + (t[i] or 1) + (u[i] or 2); s = s % 1000003 end
  return s
end, 25)
run("item twice", function (t, u, n)
  local s = 0
  for i = 1, n do
    local a = t[i]
    u[i] = a * 2
    local b = t[i]
    t[i] = b + 1; u[i] = u[i] + 0.5
    s = s + t[i] - u[i] + a
  end
  return s
end, list(8), list(8), 8)
local same = list(8)
run("item twice, one table", function (t, u, n)
  for i = 1, n do t[i] = i end
  local s = 0
  for i = 1, n do
    local a = t[i]
    u[i] = a * 2
    local b = t[i]
    t[i] = b + 1; u[i] = u[i] + 0.5
    s = s + t[i] - u[i] + a
  end
  return s
end, same, same, 8)

-- fields through metatables whose '__index' is a table, a function, or changes
local base = {x = 1, f = function (o) return o.y end}
local function indexed (o, k) return k == "z" and 5 or rawget(o, "y") end
local mts = {{__index = base}, {__index = indexed},
             {__index = setmetatable({x = 2}, {__index = base})}, {__index = {}}}
run("inherited", function (n)
  local s = 0
  for i = 1, n do
    local o = setmetatable({y = i}, mts[i % 4 + 1])
    s = s + (o.x or 7) + (o.z or 9)
    if i % 4 ~= 3 and i % 4 ~= 1 then s = s + o:f() end
    o.x = i; s = s + o.x; o.x = nil; s = s + (o.x or 3)
  end
  return s
end, 40)
run("stores by function", function (n)
  local log = 0
  local mt = {__newindex = function (t, k, v) log = log + (v or 7); rawset(t, k, v and v + 1) end}
  local s = 0
  for i = 1, n do
    local o = setmetatable({a = 1}, mt)
    o.a = i; o.b = i; o.b = 2; o[1] = i; o[1] = 3; o[2] = nil
    s = s + o.a + o.b + o[1]
  end
  return s + log
end, 40)
local store = {}
run("stores by table", function (n)
  local mt = {__newindex = store}
  local s = 0
  for i = 1, n do
    local o = setmetatable({a = 1}, mt)
    o.a = i; o.b = i; o[1] = i * 2
    s = s + o.a + store.b + store[1] + (rawget(o, "b") or 1) + (o[1] or 1)
  end
  return s
end, 40)
-- keys of all types
run("keys", function (n, keys)
  local t, s = {}, 0
  for i = 1, n do
    local k = keys[i % #keys + 1]
    t[k] = (t[k] or 0) + i; s = s + t[k] + (rawget(t, k) and 1 or 0)
    if i % 9 == 0 then t[k] = nil end
  end
  return s
end, 60, {1, 1.0, 2.5, "a", "1", true, false, print, base, 2^53, math.mininteger,
          ("long"):rep(20)})
