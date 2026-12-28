-- Rarely taken ways of lists that are copied, classes and recursion.
local unpack = table.unpack

-- {table.unpack(t)}: holes with and without '__index'; items in the hash part; a copy
-- that is not all of the constructor
local function sum(c, n) local s = 0; for i = 1, n do s = s + (c[i] or 100) end return s end
local function plain(t, n) local s = 0; for i = 1, n do local c = {unpack(t)}; s = s + sum(c, 4) + i end return s end
local function named(t, n) local s = 0; for i = 1, n do local c = {x = i, unpack(t)}; s = s + c.x + sum(c, 4) end return s end
local function after(t, n) local s = 0; for i = 1, n do local c = {i, unpack(t)}; s = s + sum(c, 5) end return s end
local function open(n, ...) local s = 0; for i = 1, n do local c = {unpack(...)}; s = s + sum(c, 4) end return s end
for _, f in ipairs{plain, named, after} do
  print(f({1, 2, 3, 4}, 30), f({1.5, nil, 3, 4}, 30), f({}, 30))
  print(f(setmetatable({1, nil, 3, 4}, {__index = function(_, k) return k * 10 end}), 30))
  print(f(setmetatable({1, nil, 3, 4}, {}), 30))
end
-- (each with a metatable that nothing has looked into yet)
local function fresh(n) local ts = {} for i = 1, n do ts[i] = setmetatable({i, nil, 3, 4}, {}) end return ts end
local function each(ts) local s = 0; for i = 1, #ts do local c = {unpack(ts[i])}; s = s + sum(c, 4) end return s end
print(each(fresh(60)), each(fresh(60)))
print(open(30, {1, 2, 3, 4}), open(30, {1, 2, 3, 4}, 2), open(30, {1, 2, 3, 4}, 2, 3))

-- the copy of a list that has a metatable has none, and gets one
local function copymeta(t, m, n)
  local s = 0
  for i = 1, n do
    local c = setmetatable({unpack(t)}, m)
    s = s + #c + c.k + (getmetatable(c) == m and 1 or 0)
  end
  return s
end
print(copymeta({1, 2, 3}, {__index = {k = 7}}, 30))
print(copymeta(setmetatable({1, 2, 3}, {__index = {k = 9}}), {__index = {k = 7}}, 30))

-- setmetatable of a new object that has one already
local function twice(a, b, n)
  local s = 0
  for i = 1, n do
    local o = setmetatable({x = i}, a)
    if i % 3 == 0 then o = setmetatable(o, b) end
    s = s + o.k + o.x
  end
  return s
end
print(twice({__index = {k = 1}}, {__index = {k = 2}}, 60))
local function again(t, a, b, n)
  local s, last = 0, {}
  for i = 1, n do
    local c, o = setmetatable({unpack(t)}, a), setmetatable({x = i}, a)
    last[1] = c; last[2] = o
    setmetatable(c, b); setmetatable(o, b)
    s = s + c.k + o.k + o.x + #c
  end
  return s
end
print(again({1, 2}, {__index = {k = 1}}, {__index = {k = 2}}, 60))

-- classes of too many names for a layout, with and without the metamethod asked for
local function big(t) for i = 1, 300 do t["n" .. i] = i end return t end
local function len(o, n) local s = 0; for i = 1, n do s = s + #o + (o[9] and 1 or 0) end return s end
local function new(m, n) local s = 0; for i = 1, n do local o = setmetatable({i}, m); s = s + #o + (o.zz or 5) end return s end
print(len(setmetatable({1, 2}, big{}), 50), len(setmetatable({1, 2}, big{__len = function() return 7 end}), 50),
      len(setmetatable({1, 2}, big{__index = function() return true end}), 50))
print(new(big{}, 50), new(big{__len = function() return 7 end}, 50), new(big{__index = {zz = 6}}, 50))
local function eq(a, b, n) local s = 0; for i = 1, n do if a == b then s = s + i end; a.q = i end return s + (rawget(a, "q") or 0) end
for _, m in ipairs{{}, {__eq = function() return true end}, {__newindex = function(t, k, v) rawset(t, k, v + 1) end}} do
  big(m); print(eq(setmetatable({}, m), setmetatable({}, m), 50))
end

-- a class in use gets a new key, a long key, the same method again, another method
local C = {}; C.__index = C
local long = ("k"):rep(50)
function C:get() return self.v end
local get, o = C.get, setmetatable({v = 1}, C)
local function run(o, n) local s = 0; for i = 1, n do s = s + o:get() end return s end
local r = {run(o, 90)}
rawset(C, "new", 1); r[#r + 1] = run(o, 90)
rawset(C, long, 1); C[1] = 1; r[#r + 1] = run(o, 90) + rawget(C, long)
rawset(C, "get", get); r[#r + 1] = run(o, 90)
rawset(C, "get", function(self) return self.v + 1 end); r[#r + 1] = run(o, 90)
print(unpack(r))

-- a function of variable arguments, and one with too few, that call themselves
local function va(n, ...) if n == 0 then return select("#", ...) end return va(n - 1, n, ...) + 1 end
local function vb(n, ...) if n == 0 then return (...) end return vb(n - 1, n) + 1 end
local function few(n, a) if n <= 0 then return a and 1 or 0 end return few(n - 1) + few(n - 2, n) end
local s = 0; for i = 1, 40 do s = s + va(i % 6) + (vb(i % 6, 2) or 0) + few(i % 8) end print(s)
