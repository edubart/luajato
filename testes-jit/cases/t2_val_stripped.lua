-- Functions without debug information have regions, too.  Which slots are variables is not
-- known there: a variable that is not read any more keeps its object alive as long as it is
-- there, but what is left of a call does not (a loop that waits for that object ends)
collectgarbage("incremental")
local function strip (f) return load(string.dump(f, true), "=stripped", "b", _ENV) end

local sum = strip(function (t)
  local s = 0
  for i = 1, #t do s = s + t[i] end
  for i, x in ipairs(t) do s = s + i * x end
  for k, x in pairs(t) do s = s - x end
  return s
end)
local list = {}
for i = 1, 100 do list[i] = i end
for i = 1, 30 do sum(list) end
print(sum(list), sum({1.5, 2, 3}), sum({}))
print(pcall(sum, {1, 2, "x"}))

-- variables that later instructions do not read, of functions within
local shared = strip(function (n)
  local a, b, fs = 0, 0.5, {}
  for i = 1, n do
    local x <const>, y = i, i * 2
    if i % 7 == 0 then fs[#fs + 1] = function () y = y + 1; a = a + y; return x + y end end
    b = b + y
    while y > n do y = y - 3; if y % 11 == 0 then break end end
  end
  local s = 0
  for r = 1, 2 do for _, f in ipairs(fs) do s = s + f() end end
  return a, b, s
end)
for i = 1, 20 do shared(50) end
print(shared(50))

-- '...', results of calls, a value that is closed
local calls = strip(function (n, ...)
  local closed = 0
  local mt = {__close = function () closed = closed + 1 end}
  local s = select("#", ...)
  local function two (x) return x, x + 1 end
  for i = 1, n do
    local c <close> = setmetatable({}, mt)
    local a, b, d = two(i)
    if d == nil then s = s + a * b end
    if i % 5 == 0 then goto on end
    s = s + select("#", two(a), ...)
    ::on::
  end
  return s, closed, ...
end)
for i = 1, 20 do calls(20, 1, 2) end
print(calls(40, 1, nil, 3))

local weak = setmetatable({}, {__mode = "v"})
local alive = strip(function (weak, n)
  local keep = {}
  weak[1] = keep
  local t = {}
  for i = 1, n do t[i % 10 + 1] = {i} end
  collectgarbage()
  return weak[1] ~= nil
end)
for i = 1, 20 do assert(alive(weak, 100)) end
print(alive(weak, 1000))

local wait = strip(function ()
  local n, fin, u = 0, false
  u = setmetatable({}, {__gc = function () fin = true end})
  repeat u = {}; n = n + 1 until fin or n > 3000000
  return fin
end)
for i = 1, 4 do print(wait()) end

-- the same with a way that is never taken, whose variables would take its place
wait = strip(function (z)
  local n, fin = 0, false
  do local p, q, r, o = 0, 0, 0, setmetatable({}, {__gc = function () fin = true end}) end
  repeat
    local u = {n}
    n = n + 1
    if n < z then local a, b, c, d = 1, 2, 3, 4 end
  until fin or n > 3000000
  return fin
end)
for i = 1, 4 do print(wait(0)) end
