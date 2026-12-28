-- closures that are only called are not made (ljit_v_fn.c): their variables are those of
-- the frames around them, exits make them, and whoever needs one as a value gets one
local function each (t, f) for i = 1, #t do f(t[i], i) end end
local function fold (t, a, f) for i = 1, #t do a = f(a, t[i]) end return a end
local function bind (f, x) return function (y) return f(x, y) end end
local function add (a, b) return a + b end
local function id (f) return f end
local L = {1, 2, 3, 4}

local cases = {}
-- variables read and written, also by two closures and through two levels
function cases.sum (n)
  local s = 0
  for i = 1, n do each(L, function (x) s = s + x * i end) end
  return s
end
function cases.shared (n)
  local s, k = 0, 0
  for i = 1, n do
    local v = i
    local function inc (d) v = v + d; k = k + 1 end
    local function get () return v end
    inc(2); s = s + get(); v = v * 2; inc(1); s = s + get()
  end
  return s, k
end
function cases.deep (n)
  local s = 0
  for i = 1, n do
    each(L, function (x) each(L, function (y) s = s + x * y + i end) end)
  end
  return s
end
-- of a function that has returned: a value, one of the closure's own, a changing one
function cases.partial (n)
  local s = 0
  for i = 1, n do s = s + bind(add, i)(1) + bind(add, 0.5)(i) end
  return s
end
local function twice (f) return function (x) return f(f(x)) end end
function cases.nested (n)
  local s = 0
  for i = 1, n do s = s + twice(twice(function (x) return x + i end))(1) end
  return s
end
local function counter (c) return function () c = c + 1; return c end end
function cases.counter (n)
  local s = 0
  for i = 1, n do local f = counter(i); s = s + f() + f() end
  return s
end
local function pair (c) return function () return c end, function (x) c = x end end
function cases.pair (n)
  local s = 0
  for i = 1, n do local get, set = pair(i); set(get() + 1); s = s + get() end
  return s
end
local function inner (c) return function () return function () return c end end end
function cases.inner (n)
  local s = 0
  for i = 1, n do s = s + inner(i)()() end
  return s
end
local function viatail (x) return id(function (y) return x - y end) end
function cases.tail (n)
  local s = 0
  for i = 1, n do s = s + viatail(i)(3) end
  return s
end
local function mixed (x) if x % 3 == 0 then x = tostring(x) end return function () return x end end
function cases.mixed (n)
  local s = 0
  for i = 1, n do s = s + mixed(i)() end
  return s
end
local function boxed (x) local t = {x, y = x} return function (d) return t[1] + t.y + d end end
function cases.boxed (n)
  local s = 0
  for i = 1, n do s = s + boxed(i)(1) end
  return s
end
-- itself, and one of the same place a turn before
function cases.rec (n)
  local s = 0
  for i = 1, n do
    local function f (k) if k == 0 then return i end return f(k - 1) + 1 end
    s = s + f(3)
  end
  return s
end
local function maker (x)
  do local t = x end
  local function f (k) if k == 0 then return x end return f(k - 1) + 1 end
  return f
end
function cases.recmade (n)
  local s = 0
  for i = 1, n do local f = maker(i); s = s + f(1) + f(2) end
  return s
end
function cases.before (n)
  local s, last = 0, id
  for i = 1, n do
    local function f (x) return x + i end
    s = s + last(1) + f(1); last = f
  end
  return s
end
-- one of two, and needed as a value on a rare way
function cases.either (n)
  local s = 0
  for i = 1, n do
    local f
    if i % 2 == 0 then f = function (x) return x + i end else f = function (x) return x - i end end
    s = s + f(1)
  end
  return s
end
function cases.stored (n)
  local s, t = 0, {}
  for i = 1, n do
    local v = i
    local function f (x) v = v + x; return v end
    s = s + f(1)
    if i % 50 == 0 then t[#t + 1] = f end
    s = s + f(2)
  end
  for i = 1, #t do s = s + t[i](i) + t[i](1) end
  return s, #t
end
function cases.equal (n)
  local s = 0
  for i = 1, n do
    local function f (x) return x + i end
    local function g (x) return x + i end
    s = s + f(1) + g(1)
    if f == g then s = s + 1000 end
    if f == f then s = s + 1 end
    if type(f) == "function" and f then s = s + 1 end
  end
  return s
end
function cases.key (n)
  local t, c = {}, 0
  for i = 1, n do local function f () return i end; t[f] = f(); c = c + 1 end
  local s = 0
  for k, v in pairs(t) do s = s + k() - v + 1 end
  return s, c
end
-- the variables end while the closure is there
function cases.close (n)
  local s, keep = 0, nil
  for i = 1, n do
    local f
    do local v = i; f = function (d) v = v + d; return v end; s = s + f(1) end
    do local w = i * 100; s = s + (w > 0 and 1 or 0) end
    s = s + f(1)
    keep = f
  end
  return s, keep(1)
end
function cases.after (n)
  local s = 0
  for i = 1, n do
    local f
    do local v = i; f = function (d) v = v + d; return v end; s = s + f(1) end
    do local w = i * 100; s = s + f(1) + w end
  end
  return s
end
function cases.within (n)
  local s = 0
  for i = 1, n do
    local f
    do local v = i; f = twice(function (d) v = v + d; return v end); s = s + f(1) end
    do local w = i * 100; s = s + f(1) + w end
  end
  return s
end
function cases.goto_ (n)
  local s = 0
  for i = 1, n do
    local k, f = 0, nil
    ::again::
    local v = k + i
    if f then s = s + f() end
    f = function () v = v + 1; return v end
    s = s + f(); k = k + 1
    if k < 3 then goto again end
  end
  return s
end
-- more upvalues than an exit's description takes, more closures than are followed
function cases.many (n)
  local a, b, c, d, e, f, g, h, k = 1, 2, 3, 4, 5, 6, 7, 8, 9
  local s = 0
  for i = 1, n do
    local function all (x) a = a + x; return a + b + c + d + e + f + g + h + k end
    s = s + all(i)
  end
  return s, a
end
function cases.lots (n)
  local s = 0
  for i = 1, n do
    each(L, function (x) s = s + x end); each(L, function (x) s = s - x * 2 end)
    each(L, function (x) s = s + i end); each(L, function (x) s = s + x + i end)
    s = s + (function () return 1 end)() + (function () return 2 end)() + (function () return i end)()
    s = s + (function () return 4 end)() + (function () return 5 end)() + (function () return i end)()
    s = s + (function () return 7 end)() + (function () return 8 end)() + (function () return i end)()
    s = s + (function () return 10 end)() + (function () return 11 end)() + (function () return i end)()
    s = s + (function () return 13 end)() + (function () return 14 end)() + (function () return i end)()
  end
  return s
end
-- more of them that are needed on a rare way than facts are kept
local src = {"local n = ... local s, t = 0, {} for i = 1, n do\n"}
for k = 1, 70 do
  src[#src + 1] = ("do local function f (x) return x + i * %d end s = s + f(1) if i %% 90 == %d then t[#t + 1] = f end end\n"):format(k, k)
end
src[#src + 1] = "end for i = 1, #t do s = s + t[i](i) end return s, #t"
cases.rare = load(table.concat(src))
-- varargs, methods, metamethods, pcall
function cases.varargs (n)
  local s = 0
  for i = 1, n do s = s + (function (...) return select("#", ...) + ... + i end)(1, 2, 3) end
  return s
end
local mt = {__index = function (t, k) return (function () return k + 1 end)() end}
function cases.meta (n)
  local s, t = 0, setmetatable({}, mt)
  for i = 1, n do s = s + t[i] end
  return s
end
function cases.pcall (n)
  local s = 0
  for i = 1, n do
    local ok, v = pcall(function (x) if i % 40 == 0 then error("e" .. i, 0) end s = s + x; return i end, 1)
    s = s + (ok and v or #v)
  end
  return s
end

local names = {}
for k in pairs(cases) do names[#names + 1] = k end
table.sort(names)
for _, k in ipairs(names) do
  local f = cases[k]
  for _ = 1, 30 do f(5) end
  print(k, f(200)); print(k, f(301))
end
