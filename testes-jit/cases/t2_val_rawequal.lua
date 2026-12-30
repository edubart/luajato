-- rawequal in regions: of values whose types are known, of any type, of tables that are
-- not made, and in an '__eq'

local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(i, ...) end
  print(name, r, f(300, ...))
end

local nan, long = 0/0, ("long"):rep(20)
local P = setmetatable({}, {__eq = function () return true end})
local Q = setmetatable({}, getmetatable(P))
local co = coroutine.create(print)

-- each pair alone: its types are known
local pairs2 = {
  {1, 1}, {1, 2}, {1, 1.0}, {2.0, 2}, {2.5, 2}, {1.5, 1.5}, {1.5, 2.5}, {0.0, -0.0}, {nan, nan},
  {(1 << 53) + 1, 2.0^53}, {math.mininteger, -2.0^63}, {math.maxinteger, 2.0^63},
  {"a", "a"}, {"a", "b"}, {long, ("long"):rep(20)}, {long, ("gnol"):rep(20)}, {long, "a"},
  {"1", 1}, {P, P}, {P, Q}, {P, 1}, {print, print}, {print, type}, {run, run}, {run, print},
  {string.gmatch("a", "a"), print}, {io.stdout, io.stdout}, {io.stdout, io.stderr}, {co, co}, {co, P},
  {true, true}, {true, false}, {false, false}, {false, nil}, {nil, nil}, {nil, 0}, {0, false},
  {debug.upvalueid(run, 1), debug.upvalueid(run, 1)}, {debug.upvalueid(run, 1), 1},
}
for k = 1, #pairs2 do
  local x, y = pairs2[k][1], pairs2[k][2]
  local f = load[[
    local n, x, y = ...
    local c, d, v = 0, 0
    for i = 1, n do
      if rawequal(x, y) then c = c + 1 end
      if not rawequal(y, x) then d = d + i end
      v = rawequal(x, x)
    end
    return c .. " " .. d .. " " .. tostring(v)]]
  run(k, f, x, y)
end

-- all of them at one place
local flat = {}
for k = 1, #pairs2 do flat[2 * k - 1], flat[2 * k] = pairs2[k][1], pairs2[k][2] end
local function mixed (n, step)
  local c, h = 0, 0
  for i = 1, n do
    local x, y = flat[i % #flat + 1], flat[(i * step) % #flat + 1]
    if rawequal(x, y) then c = c + 1; h = (h * 31 + i) & 0xffffff end
  end
  return c .. " " .. h
end
for step = 1, 8 do run("mixed " .. step, mixed, step) end
run("mixed long", mixed, #flat + 1)

-- integers and floats at one place, and a value that changes its type late
run("numbers", function (n)
  local t, c = {1, 1.0, 2, 2.5, 3.0, 3}, 0
  for i = 1, n do if rawequal(t[i % 6 + 1], t[(i + 1) % 6 + 1]) then c = c + i end end
  return c
end)
run("late", function (n)
  local x, c = 7, 0
  for i = 1, n do
    if i == 250 then x = 7.0 elseif i == 270 then x = "7" elseif i == 290 then x = P end
    if rawequal(x, 7) then c = c + 1 end
    if rawequal(x, P) then c = c + 1000 end
  end
  return c
end)

-- integers that change in the loop, and floats kept beside a call
run("counters", function (n)
  local c, s = 0, 0.5
  for i = 1, n do
    for j = 1, 5 do if rawequal(i % 5, j) then c = c + j end end
    if rawequal(long .. "x", long .. (i % 3 == 0 and "x" or "y")) then s = s + 0.25 end
  end
  return c .. " " .. s
end)
run("floats kept", function (n, l)
  local s, u, v = 0.5, 1.25, 0
  for i = 1, n do
    s = s + u; u = u * 0.99
    if rawequal(l[i % 4 + 1], l[i % 3 + 1]) then v = v + s end
  end
  return ("%.10g"):format(s + v)
end, {long, ("long"):rep(20), 1.5, "a"})

-- tables that are not made, with and without '__eq'
run("new", function (n, mt)
  local c = 0
  for i = 1, n do
    local a, b = {i}, setmetatable({i}, mt)
    local d = i % 2 == 0 and a or b
    if rawequal(a, b) then c = c + 1000000 end
    if rawequal(a, a) and rawequal(b, b) then c = c + 1 end
    if rawequal(d, a) then c = c + a[1] end
    if rawequal(b, P) or rawequal(P, a) or rawequal(a, i) or rawequal(nil, b) then c = -1 end
  end
  return c
end, getmetatable(P))

-- operators that ask it
local C = {}
C.__eq = function (a, b) return rawequal(a, b) or rawequal(a.v, b.v) end
local objs = {}
for i = 1, 6 do objs[i] = setmetatable({v = i % 3}, C) end
run("__eq", function (n)
  local c = 0
  for i = 1, n do if objs[i % 6 + 1] == objs[i * 5 % 6 + 1] then c = c + i end end
  return c
end)

-- its results and arguments: none, too few, too many
run("results", function (n)
  local c = 0
  for i = 1, n do
    rawequal(i, i)
    local a, b = rawequal(i, 3)
    if a and b == nil then c = c + 1 end
    c = c + select("#", rawequal(i, 1, 2)) + select("#", (rawequal(1, i)))
  end
  return c
end)
local function tail (x, y) return rawequal(x, y) end
run("tail", function (n) local c = 0; for i = 1, n do if tail(i & 3, 2) then c = c + 1 end end return c end)
print(pcall(function () for i = 1, 200 do if i < 150 then rawequal(i, i) else rawequal(i) end end end))
print(pcall(function () for i = 1, 200 do rawequal() end end))

-- replaced in the middle of a loop
local rawequal0 = rawequal
run("replaced", function (n)
  local c = 0
  for i = 1, n do
    if i == 200 then rawequal = function (a, b) return a ~= b end end
    if rawequal(i, 220) then c = c + 1 end
  end
  rawequal = rawequal0
  return c
end)
