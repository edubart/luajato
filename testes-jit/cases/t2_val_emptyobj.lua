-- tables without a node of their own (all share one, whose key is dead): their fields and
-- methods are those of their class, until they get a key; and long chains of '__index'
local function chain (n, last)
  local all = {last}
  for i = 2, n do all[i] = setmetatable({}, {__index = all[i - 1]}) end
  return all
end

for _, n in ipairs{1, 2, 3, 9, 15, 16, 17, 18, 40} do
  local all = chain(n, {x = 1, y = 2.5, f = function (o, v) return v + o.x end})
  local function run (o)
    local s, k = 0, 0
    for i = 1, 60 do
      s = s + o.x * i - o.y
      k = o:f(k) + (o.none and 1 or 0)
      if i == 30 then all[n // 2 + 1].x = 7 end       -- in the middle
      if i == 40 then all[n].y = i end                -- in the object
      if i == 50 then all[n // 2 + 1].x = nil end
      if i == 50 and n < 3 then all[1].x = 3 end
    end
    return s, k
  end
  print(n, run(all[n]))
end

-- methods of objects that have a key only at times
local C = {}; C.__index = C
function C:get (i) return i end
local D = {}; D.__index = D
function D:get (i) return -i end
local function own () return 1000 end

local function methods (objects, f)
  local s = 0
  for i = 1, 80 do
    local o = objects[i % #objects + 1]
    s = s + o:get(i)
    if f then f(o, i) end
  end
  return s
end
local function new (class, n)
  local t = {}
  for i = 1, n do t[i] = setmetatable({}, class) end
  return t
end
for _ = 1, 3 do
  print(methods(new(C, 3)))
  print(methods(new(D, 1)))
  print(methods(new(C, 1), function (o, i) if i == 40 then o.get = own end end))
  print(methods(new(C, 1), function (o, i) if i == 40 then o.other = own end end))
  print(methods(new(C, 1), function (o, i) if i == 40 then o[1] = own end end))
  print(methods(new(C, 2), function (o, i) if i == 40 then setmetatable(o, D) end end))
  print(methods(new(C, 2), function (o, i)
    if i == 40 then C.get = D.get elseif i == 60 then C.get = function (_, k) return k end end
  end))
  local mixed = new(C, 2); mixed[3] = setmetatable({get = own}, C); mixed[4] = new(D, 1)[1]
  print(methods(mixed))
end

-- a class that is empty itself, and one that gets its first key
local E = {}
local function absent (o)
  local n = 0
  for i = 1, 60 do
    if o.x == nil then n = n + 1 end
    if i == 30 then E.__index = {x = 1} elseif i == 45 then E.__index = nil end
  end
  return n
end
print(absent(setmetatable({}, E)), absent(setmetatable({}, E)))
