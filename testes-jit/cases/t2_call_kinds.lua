-- calls whose function changes from turn to turn: C functions, Lua functions, a table with
-- '__call', in the region's own function, in one that is inlined, and in a return
local floor, ceil, abs, max, type, select = math.floor, math.ceil, math.abs, math.max, type, select
local up = 0
local function f1 (x) up = up + 1; return x * 4 end
local function f2 (x, y) return y or x, x end
local obj = setmetatable({}, {__call = function (_, x) return x + 0.5 end})

local function apply (fs, x) return (fs[x % #fs + 1](x)) end      -- inlined
local function tail (fs, x) return fs[x % #fs + 1](x, 1) end
local function open (fs, x) return select("#", fs[x % #fs + 1](x, 1)) end

local sets = {
  {floor, ceil}, {f1, floor}, {f1, f2, abs}, {abs, f1, ceil, f2}, {max, f1, floor, f2, abs},
  {obj, f1, floor}, {floor, tostring}, {f1, type}, {select, f1},
}
local function show (...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = tostring(t[i]) end
  print(table.concat(t, " "))
end

local function run (fs, n)
  local s, last = 0
  for i = 1, n do
    local f = fs[i % #fs + 1]
    local v = f(i, 2)                       -- of any type
    if type(v) == "number" then s = s + v else last = v end
    v = apply(fs, i)
    if type(v) == "number" then s = s - v // 2 end
    s = s + open(fs, i)
    v = tail(fs, i)
    if v ~= nil then last = v end
  end
  return s, last, up
end
for r = 1, 3 do
  for i, fs in ipairs(sets) do show(i, run(fs, 60)) end
end

-- the same function for a whole loop, another one for the next: its check does not go
-- before the loop once that is known
local function whole (f, n)
  local s = 0
  for i = 1, n do s = s + f(i + 0.25) end
  return s
end
for r = 1, 40 do
  local fs = {floor, f1, ceil, abs}
  whole(fs[r % 4 + 1], 30)
end
show(whole(floor, 50), whole(f1, 50), whole(ceil, 50), whole(abs, 50), whole(math.sqrt, 4))

-- by a condition; then something that is no function
local function either (n, g)
  local s = 0
  for i = -n, n do
    local x = i * 0.75
    s = s + (x > 0 and floor or g)(x)
  end
  return s
end
for r = 1, 20 do either(20, ceil) end
show(either(30, ceil), either(30, f1), either(30, obj))
show(pcall(either, 3, 5) == false, pcall(either, 3, nil) == false)
show(either(30, ceil))

-- assert on a way that was never taken when this was compiled
local function mark (t, k) assert(not t[k], "there"); t[k] = k end
for r = 1, 40 do
  local t = {}
  for i = 1, 40 do mark(t, i) end
  for i = 1, 5 do mark(t, "k" .. i) end
end
local t = {}
for i = 1, 10 do mark(t, i) end
show(select(2, pcall(function () for i = 20, 1, -1 do mark(t, i) end end)))
show(#t, t[11])
local function sure (n) for i = 1, n do assert(i < n or n < 50, i) end return n end
for r = 1, 40 do sure(30) end
show(pcall(sure, 60))
local function both (x) return assert(x ~= 7 and x, "seven") end
local function allof (n) local s = 0; for i = 1, n do s = s + both(i) end return s end
for r = 1, 40 do allof(6) end
show(pcall(allof, 9))

-- type of a value that may be nil
local function kinds (t, n)
  local c = 0
  for i = 1, n do
    local v = t[i]
    if type(v) == "nil" then c = c + 1 end
    if math.type(v or i) == "integer" then c = c + 100 end
  end
  return c
end
for r = 1, 40 do kinds({1, 2, 3}, r % 2 == 0 and 3 or 5) end
show(kinds({1, nil, 3, "x", {}, 2.5}, 9))

-- the function's register is read from memory: a closure is made between it and the call
local function second (a) return up, a end
local function kind (a) return type(a) end
local function made (n, fs)
  local bad = 0
  for i = 1, n do
    local g = {fs[i % #fs + 1](function () return i end)}
    if #fs == 2 and g[1] ~= (i % 2 == 0 and up or "function") then bad = bad + 1 end
  end
  return bad
end
local bad = 0
for r = 1, 40 do bad = bad + made(60, r % 2 == 0 and {second, kind} or {type}) end
show(bad)

-- 'pcall' by turns with another C function: that it is 'pcall' says nothing of its argument
local function one () return 1 end
local function hundred () return 100 end
local function turns (g, f)
  local s = 0
  for i = 1, 20 do
    local h = g[i % 2 + 1]
    local _, b = h(f)
    s = s + (b or 0)
  end
  return s
end
for _, g in ipairs {{pcall, type}, {type, pcall}} do
  for r = 1, 60 do turns(g, one) end
  show(turns(g, one), turns(g, hundred), turns(g, one))
end
