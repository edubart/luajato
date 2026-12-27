-- a new object whose class is one of two, and another new object of the class whose
-- method is called: that is the example for the class only (t2.val.newex)
local V, W = {}, {}; V.__index = V; W.__index = W
function V.get (a) return a.x end
function W.get (a) return a.x * 2 + 1 end
local kept
local function f (n)
  local s = 0
  for i = 1, n do
    local c = i % 2 == 0 and V or W
    local v = setmetatable({z = i, u = 1, x = i}, V)
    local w = setmetatable({z = i, u = 1, x = i}, W)
    local o = setmetatable({x = i, y = 1}, c)
    kept = v; kept = w; kept = o
    s = s + o:get() + o.y + v:get() + w:get()
  end
  return s
end
for t = 1, 9 do
  print(f(t * 30), kept.y, kept.z)
end
-- the same for the copy of a list that gets a class twice: no other table gets one meanwhile
local function one () return 1 end
local function two (a) return a[1] end
local function three (a) return a[2] end
local cl = {{m = one}, {m = two}, {x = 1, m = three}}
for _, c in ipairs(cl) do c.__index = c end
local own, l = {1, m = two}, {4, 5, 6}
local function copies (n, k)
  local s = 0
  for i = 1, n do
    local o = own
    local c = {table.unpack(l)}
    setmetatable(c, cl[k])
    s = s + c:m()
    setmetatable(c, cl[1])
  end
  return s
end
local s = 0
for r = 1, 600 do s = s + copies(12, r % 3 + 1) end
print(s, getmetatable(own))
