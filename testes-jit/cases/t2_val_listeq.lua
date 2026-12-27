-- lists of classes with '__eq', '__len' or '__index' in table.move and table.sort (also
-- with a function that compares), iterators whose values have several types
local calls = 0
local function class (name, f)
  return {[name] = function (...) calls = calls + 1; return f(...) end}
end
local eq = class("__eq", function () return false end)
local len = class("__len", function () return 3 end)
local index = class("__index", function (_, k) return k end)
local plain = {__name = "plain"}

local function run (name, f, ...)
  calls = 0
  local r
  for i = 1, 60 do r = f(i, ...) end
  print(name, r, f(200, ...), calls)
end
local function sum (t)
  local s = ""
  for i = 1, #t do s = s .. tostring(rawget(t, i)) .. " " end
  return s
end

run("move eq", function (n)
  local a, b = setmetatable({1, 2, 3}, eq), setmetatable({4, 5, 6}, plain)
  for i = 1, n do a[1] = i; table.move(a, 1, 2, 2, b); table.move(b, 1, 2, 2, a) end
  return sum(a) .. sum(b)
end)

local function sorted (mt, less)
  return function (n)
    local t
    for i = 1, n do t = setmetatable({5, i, 3, 1}, mt); table.sort(t, less) end
    return rawget(t, 1) .. rawget(t, 2) .. rawget(t, 3) .. rawget(t, 4)
  end
end
local function less (a, b) return a > b end
for _, f in ipairs{less, false} do
  run("sort plain", sorted(plain, f or nil))
  run("sort eq", sorted(eq, f or nil))
  run("sort len", sorted(len, f or nil))
  run("sort index", sorted(index, f or nil))
end

-- a Lua function as iterator, which gives values of several types
local function nextof (t, i)
  if i < 9 then return i + 1, t[i % 3 + 1] end
end
local function keys (t, k)
  k = k == nil and 1 or type(k) == "number" and "k" .. k or k == "k1" and 2 or nil
  return k, k and t[1]
end
run("iterator", function (n, t)
  local s, c = 0, ""
  for i = 1, n do
    for j, v in nextof, t, 0 do s = s + j; if v == "x" then s = s + 1 end end
    c = ""
    for k, v in keys, t do c = c .. k .. tostring(v) end
  end
  return s .. c
end, {1.5, "x", true})
