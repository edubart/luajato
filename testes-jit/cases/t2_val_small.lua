-- small programs that each need one condition of the region compiler: cut down from random
-- ones, the only ones that noticed when it was left out.  Each begins with new functions
local P = {

-- a function that calls itself last, with another function each time
[==[local function add(a) return function (x) return x + a end end
  local function self(n, s, f)
    if n <= 0 then return s end
    f = f or add(n); s = f(s) % 1000
    return self(n - 2, s, add(s))
  end
  local s = ""
  for r = 1, 9 do s = s .. self(9, r) .. " " end
  return s]==],

-- the order of keys that new objects get late, against that of tables filled from outside
[==[local same, n = 0, 0
  local function keys(t)
    local s = ""
    for i = 1, 4 do
      rawset(t, "late" .. i, i)
      for k in next, t do s = s .. k .. "," end
    end
    return s
  end
  for v = 1, 8 do
    local src = ([=[return function (k, r)
      local t
      for i = 1, 4 do
        t = {}; t.oneV = k; t.twoV = 2.5; t.xV = 1
        for j = 1, k % 5 do
          local n = {}; n.twoV = 2.5; n.xV = 1; n.oneV = k; n.twoV = t.twoV; t = n
        end
      end
      if r then return t end
    end]=]):gsub("V", v)
    local f = load(src)()
    for k = 1, 90 do
      local t = f(k, k == 41 or k > 80)
      if t then
        local w = {}
        for _, name in ipairs(k % 5 == 0 and {"one", "two", "x"} or {"two", "x", "one"}) do
          rawset(w, name .. v, 1)
        end
        n = n + 1; if keys(t) == keys(w) then same = same + 1 end
      end
    end
  end
  return n .. " " .. same]==],

-- a comparison in an inlined function ends an inner loop
[==[local function less(x, y) return x < y end
  local function f(n, k)
    local s = 0
    for i = 1, n do
      local x, y, n = i % 11, i * k % 11, 0
      repeat n = n + 1; y = y + 1 until less(s % 7, x) or n > 3
      s = s + n
    end
    return s
  end
  return f(615, 1) .. " " .. f(615, 2) .. " " .. f(615, 3)]==],

-- nil compared with a new object that has '__eq'
[==[local M = {__eq = function () return true end}
  local function f(k)
    local s = 0
    for i = 1, k do
      local a = {v = i}
      local b = setmetatable({v = i, a}, M)
      s = s + (getmetatable(a) == b and 17 or 19)
    end
    return s
  end
  local s = 0
  for i = 1, 60 do s = s + f(i) end
  return s]==],

-- 'ipairs' with all results of a function
[==[local function tab(x)
    return type(x) == "table" and x or type(x) == "string" and {x, x} or nil
  end
  local function f(n, a, b)
    local c = 0
    for i = n, n + 6 do
      for k, q in ipairs(tab("")) do tab(b)[i] = 0.5; c = c + k end
    end
    for i = 1, n do
      for k, q in ipairs(tab(a)) do c = c + k end
    end
    return c
  end
  local s = ""
  for r = 1, 40 do
    local ok, v = pcall(f, r % 40, r % 3 == 0 and {r} or "z", {y = r})
    s = s .. tostring(ok and v) .. " "
  end
  return s]==],

-- a sum that the first turn makes a float, with another way that sets it
[==[local fs, is, s = {}, {}, ""
  for i = 1, 60 do fs[i] = i / 8; is[i] = i * 6 % 11 end
  local function f(n)
    local s1, s4 = 0, (1 << 53) + 1
    for i = 1, n do
      s1 = s1 - fs[is[i] + 1]
      s4 = s4 + fs[i] * 0.5
      if i % 8 == 0 then s1 = fs[is[i] + 1] - s1 / 1.5 end
    end
    return s1, s4
  end
  for r = 1, 40 do s = s .. ("%.14g %.14g "):format(f(r % 11 == 0 and 0 or 60)) end
  return s]==],

-- a float is stored by another name for the table whose integer the loop goes on with
[==[local s = ""
  local function f(o, q, n)
    for i = 1, n do
      o.w = o.w - 3
      if i % 8 == 7 then q.w = q.w + 0.5 end
      if i % 8 == 0 then q.w = 1 end
    end
  end
  local function g(t, u, n)
    for i = 1, n do
      t[1] = t[1] - 3
      if i % 8 == 7 then u[1] = 2.5 end
      if i % 8 == 0 then u[1] = 1 end
    end
  end
  for r = 1, 40 do
    local o, q, t, u = {w = 1}, {w = 2}, {1}, {2}
    if r % 4 == 0 then q = o; u = t end
    f(o, q, 50); g(t, u, 50)
    s = s .. o.w .. " " .. q.w .. " " .. t[1] .. " " .. u[1] .. " "
  end
  return s]==],

-- a new field that is read again at once, in tables of several layouts
[==[local s = ""
  local v
  local function n() return v or 0.5 end
  local function f(p) p.new = n() + 1; local s = p.new; return s end
  for r = 1, 52 do
    local p = {}
    for i = 1, r % 5 do p[i] = i end
    if r % 3 == 0 then p.x = 1 end
    s = s .. f(p) .. " " .. p.new .. " " .. (p.x or 0) .. " "
  end
  return s]==],

-- a closure of an inlined function calls a function that is a variable further out
[==[local function num(v) if type(v) == "number" and v < 1e5 then return v end return 0 end
  local function add(a) return function () return num(a) end end
  local function run(n)
    local z = 0
    for i = 1, n do z = z + num(add(2)()) end
    return z
  end
  local s = 0
  for i = 1, 40 do s = s * 3 % 9973 + run(i) end
  return s]==],

-- an object compared with itself, whose metamethod would say something else
[==[local n = 0
  local M = {__eq = function (a, b) return false end}
  local N = {__eq = function (a, b) n = n + 1; return true end}
  local function f(k)
    local s = 0
    for i = 1, k do
      local a, b = setmetatable({i}, M), setmetatable({i}, N)
      local c = a
      if a == c then s = s + 1 end
      if b ~= b then s = s + 100 end
      if a == b then s = s + 1000 end
    end
    return s
  end
  local s = 0
  for i = 1, 40 do s = s + f(i) end
  return s .. " " .. n]==],

-- a field with numbers of both types whose integers grow beyond what a float holds
[==[local s = ""
  local function f(o, n) for i = 1, n do o.v = o.v + o.v + 1 end end
  for r = 1, 60 do
    local o, q = {v = r % 3 == 0 and 0.5 or 1}, {v = r % 3 == 0 and 0.5 or 1}
    f(o, r); f(q, 61 - r)
    s = s .. o.v .. " " .. q.v .. " "
  end
  return s]==],

-- 'next' over a table with values of several types, after one with a single value
[==[local T, s, names = {}, 0, {"a", "b", "c", "d", "e", "f", "g"}
  local vals = {function () return 1 end, {}, 1, "x", true, 2.5}
  local src = [[return function (t, T)
    local n = 0
    for k, v in next, t do
      if v == T then n = n + 1000 elseif type(v) == "table" then n = n + #v + 1
      elseif type(v) == "function" then n = n + v() * 10 else n = n + #tostring(v) * 100 end
    end
    return n
  end]]
  for a = 1, 6 do for b = 1, 6 do for c = 1, 7 do
    local f, t = load(src)(), {}
    t[names[c]] = vals[a]; t[names[c % 7 + 1]] = vals[b]; t[names[(c + 2) % 7 + 1]] = vals[a]
    s = (s * 31 + f({2.5}, T) + f(t, T)) % 1000003
  end end end
  return s]==],
}
for i = 1, #P do print(i, assert(load(P[i], "=p" .. i))()) end
