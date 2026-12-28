-- A closure stored in a field comes back from the load behind it, also where that field held a
-- table when the loop was compiled: the table is no example of the closure (vexof)
local function f (O, L, n)
  local s = 0
  for i = 1, n do
    local o = O[i % 2 + 1]
    local v = o.b
    if type(v) == "function" then s = s + 1 end
    if type(L[1]) == "table" then s = s + 2 end
    o.b = function (x) return x + i end
    o.sub.a = true
    v = o.b
    if type(v) == "function" then s = s + v(1) end
  end
  return s
end
local function objects (n)
  local O = {}
  for i = 1, n do
    local o = {}
    for j = 1, i - 1 do o["f" .. j * i] = j end
    if i % 2 == 0 then o.b = i o.a = "x" else o.a = i o.b = {v = i} end
    o.sub = {a = i}
    O[i] = o
  end
  return O
end
-- short loops with new objects at each call reach it at the usual threshold, too
local s = 0
for r = 1, 400 do for _, n in ipairs {2, 6, 3, 6, 2, 2} do s = s + f(objects(n), {1}, 5) end end
print(s)
for _, n in ipairs {2, 6, 3, 6, 2, 2} do print(f(objects(n), {1}, 150)) end
