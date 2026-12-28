-- 'ipairs' over lists of strings, short and long ones (two tags), that have a class: where
-- does the loop end?  As t2_val_classlist.lua for one tag
local long = ("x"):rep(50)
local function strings(n) local t = {}
  for i = 1, n do t[i] = i % 3 == 0 and long .. i or "s" .. i end
  return t end
local source = [[
  local ts = ...
  local n, k = 0, 0
  for j = 1, #ts do for i, s in ipairs(ts[j]) do n = n + #s; k = k + i end end
  return n, k]]
local function late(n, key, v) local t = strings(n); t[key] = v; return t end
local function run(name, class, list, other, class2)
  local f = load(source)  -- (a function of its own each: it learns)
  local ts = {}
  for i = 1, 4 do ts[i] = setmetatable(list, class) end
  for _ = 1, 60 do f(ts) end
  ts[3] = setmetatable(other, class2 or class)
  for _ = 1, 3 do print(name, pcall(f, ts)) end
end
local C = {name = "class"}; C.__index = C
local parent = setmetatable({}, {__index = {}})
for _, n in ipairs{1, 7, 8, 9, 20} do
  run("length", C, strings(n), strings(n + 1))
  run("parent", {__index = parent}, strings(n), strings(3))
end
run("nil", C, strings(20), late(20, 11))
run("nil early", C, strings(20), late(20, 3))
run("first", C, strings(20), late(20, 1))
run("hash", C, strings(8), late(8, 10, "far"))
local h = {[1] = "a", [2] = long, [3] = "c"}
run("all in hash", C, strings(5), h)
run("other type", C, strings(20), late(20, 11, {}))
run("fields", C, late(5, "k", 1), late(9, "k", 1))
run("only later", nil, strings(9), strings(10), C)
run("only later, item", nil, strings(9), strings(5), {__index = {[6] = "six"}})
run("only first", C, strings(9), strings(10), {})
run("empty", C, strings(5), {})
-- the class has the next item, a function or a circle comes instead
run("item", {__index = {[6] = "six", [7] = long}}, strings(5), strings(4))
run("item later", {__index = {[6] = "six"}}, strings(9), strings(5))
run("function", {__index = function(_, i) return i < 9 and "f" .. i or nil end}, strings(5), strings(12))
local circle = {}; circle.__index = setmetatable(circle, circle)
run("circle", {__index = C}, strings(5), strings(5))
print(pcall(function() for _ = 1, 40 do for _ in ipairs(setmetatable(strings(5), circle)) do end end end))
-- strings without a class, and one that comes by a metatable without '__index'
run("no index", {}, strings(9), strings(10))
