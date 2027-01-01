-- Functions that call themselves in the place of a return: one loop of the region
-- ('vselfturn').
-- (the only test known to notice t2.val.selfargs)

local function rep (n, f, ...)
  local r
  for i = 1, n do r = f(i, ...) end
  return r
end

-- several calls, missing and surplus arguments, integers that become floats
local function collatz (n, k)
  if n == 1 then return k end
  if n % 2 == 0 then return collatz(n // 2, (k or 0) + 1) end
  return collatz(3 * n + 1, (k or 0) + 1, "surplus")
end
print(rep(200, function (i) return collatz(i + 26) end))

local function half (x, n, d)
  if n == 0 then return x, d end
  return half(x / 2 + 1, n - 1)            -- 'd' gets nil
end
print(half(8, 0, "d"))
print(rep(200, function (i) return select("#", half(i, 20, 1)) + half(i, 20, 1) end))

-- a call in the middle of an inner loop; what the loops leave
local function find (t, i, lim)
  while i <= #t do
    local v = t[i]
    if v > lim then return find(t, i + 1, lim + v) end
    i = i + 1
  end
  return i + lim
end
local list = {}
for i = 1, 60 do list[i] = i * 7 % 31 end
print(rep(200, function () return find(list, 1, 3) end))

-- objects that the next turn gets
local function walk (p, n)
  if n == 0 then return p.x * 1000 + p.y end
  return walk({x = p.y, y = p.x + 1}, n - 1)
end
print(rep(200, function (i) return walk({x = i, y = 2}, i % 9 + 5) end))
local function keep (n, last)
  if n == 0 then return last end
  return keep(n - 1, {n = n, up = last})
end
print(rep(200, function () return keep(30).up.up.n end))

-- extra arguments: the same ones, others, and the way out
local function rot (n, a, b, ...)
  if n == 0 then return a, b, select("#", ...), ... end
  return rot(n - 1, b, a, ...)
end
print(rot(3, 1, 2))
for i = 1, 200 do
  local a, b, n, x, y = rot(i % 31, 1, 2, i, nil)
  assert(a == i % 31 % 2 + 1 and b == 3 - a and n == 2 and x == i and y == nil)
end
local function shift (n, a, ...)
  if n == 0 then return a, select("#", ...) end
  return shift(n - 1, ...)
end
local function swap (n, ...)
  local a, b = ...
  if n == 0 then return a, b end
  return swap(n - 1, b, a)
end
local function drop (n, a, ...)
  if n == 0 then return a, ... end
  if n % 5 == 0 then return drop(n - 1, a) end
  return drop(n - 1, a + 1, ...)
end
for i = 1, 200 do
  local a, n = shift(2, i, i + 1, i + 2, i + 3)
  assert(a == i + 2 and n == 1)
  a, n = swap(i % 7, 1, 2)
  assert(a == i % 7 % 2 + 1 and n == 3 - a)
  a, n = drop(i % 11, 0, "x")
  assert(n == (i % 11 < 5 and "x" or nil))
end

-- arguments of all types that take turns, with a call out of a counted loop
local sum = 0
local function num (x)
  if type(x) == "number" then return x end
  return type(x) == "table" and x.v or #tostring(x)
end
local function turn (n, p, q, r)
  if n <= 0 then return r end
  if n % 5 == 1 then return turn(n - 1, p, 2.0, r) end
  for i = 1, 2 do
    sum = sum + num(p) % 3
    if (n + i) % 6 == 0 then return turn(n - 1, p, q, sum) end
  end
  return turn(n - 1, q, r, p)
end
for i = 1, 300 do turn(30, i * 0.5, {v = i, i}, i % 9) end
print(sum)

-- an argument that is another parameter's old value: both are in memory when an exit, in the
-- place of a call that has not run yet, stores one over the other (t2.val.selfargs)
local function size (x) return x and #tostring(x) or 0 end
local function mix (n, a, b, c, ...)
  if n <= 0 then return "end" end
  if n % 5 == 2 then return mix(n - 2, n, a, b - 1, ...) end
  local t = {b}
  if t[1] == 3 then return t end
  return mix(n - 1, size() * 0.5, n, 3 + size() + size(b), ...)
end
for i = 1, 90 do
  local r = mix(23)
  if i % 30 == 0 then print(type(r) == "table" and r[1] or r) end
end

-- in a new coroutine each time: slots of parameters that take turns have nothing else in them
do
  local sum = 0
  local function num (x) return type(x) == "table" and x.v or x and #tostring(x) or 0 end
  local function turn (n, a, b, c)
    if n <= 0 then return a, b, c end
    if n % 5 == 1 then return turn(n - 1, a, 2.0, c) end
    for i = 1, 2 do sum = sum + num(a) end
    return turn(n - 1, b, c, a)
  end
  for i = 1, 60 do
    local a, b, c = coroutine.wrap(turn)(30, i * 0.5, {v = i}, i % 9)
    if i % 20 == 0 then print(num(a), num(b), num(c), sum) end
  end
end

-- another closure of the same function
local function make (step, other)
  local function f (n, s)
    if n <= 0 then return s end
    if other and n % 4 == 0 then return other(n - 1, s) end
    return f(n - 1, s + step)
  end
  return f
end
local f1 = make(1)
local f2 = make(100, f1)
print(rep(300, function (i) return f2(i % 23 + 6, 0) end), rep(300, function (i) return f1(i % 23, 0) end))
local function var (n, s)                  -- (a variable that changes)
  if n == 0 then return s end
  return var(n - 1, s + 1)
end
print(rep(200, function () return var(40, 0) end))
do
  local old = var
  local n = 0
  var = function (k, s) n = n + 1; if k > 30 then return old(k - 1, s) end return -s end
  print(rep(200, function () return old(40, 0) end), n)
  var = old
end

-- frames say so, also those that a failed check or an error makes
local function where (n, m)
  if n == 0 then
    local i = debug.getinfo(1, "t")
    return i.istailcall and m or -m
  end
  return where(n - 1, m)
end
print(rep(200, function (i) return where(i % 3, 7) end), where(0, 7), where(1, 7))
local function bad (n, t)
  if n == 0 then return t.x.y end
  return bad(n - 1, t)
end
for i = 1, 200 do assert(not pcall(bad, 20, {})); assert(not pcall(bad, 0, {})) end
local function trace (n)
  local _, m = xpcall(function () local r = bad(n, {}); return r end, debug.traceback)
  return (m:gsub("%[C%].*", ""))
end
print(trace(0)); print(trace(1)); print(trace(20))

-- coroutines, metamethods, iterators
local function gen (n, s)
  if n % 3 == 0 then s = s + coroutine.yield(n) end
  if n <= 0 then return "end", s end
  return gen(n - 1, s)
end
for _ = 1, 40 do
  local co, s = coroutine.wrap(gen), 0
  local v, w = co(30, 0)
  while v ~= "end" do s = s + v; v, w = co(1) end
  assert(s == 165 and w == 11)
end
local mt = {}
local function look (t, k)
  if k == 0 then return "none" end
  local v = rawget(t, k)
  if v then return v end
  return look(t, k - 1)
end
mt.__index = look
local sparse = setmetatable({[3] = "three", [20] = "twenty"}, mt)
print(rep(200, function (i) return sparse[i % 30 + 1] end), sparse[2], sparse[19], sparse[90])
local function odd (t, i)
  i = i + 1
  local v = t[i]
  if v == nil then return nil end
  if v % 2 == 1 then return i, v end
  return odd(t, i)
end
print(rep(200, function () local s = 0; for i, v in odd, list, 0 do s = s + i * v end return s end))

-- loops whose first instruction is a loop, and functions that make closures
local function first (n, s)
  while n % 2 == 1 do n = n - 1; s = s + 1 end
  if n == 0 then return s end
  return first(n - 1, s)
end
print(rep(200, function (i) return first(i % 40, 0) end))
local function close (n, l)
  local function get () return n end
  if n == 0 then return l() end
  return close(n - 1, n % 2 == 0 and get or l)
end
print(rep(200, function (i) return close(i % 9 + 2, print) end))
