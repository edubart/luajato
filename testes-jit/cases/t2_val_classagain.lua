-- methods of classes that are made again and again, with the same code or another, and of
-- objects that were not there yet when their loop was compiled
local function class(kind)
  local C = {}
  C.__index = C
  function C.new(v) return setmetatable({v = v}, C) end
  if kind == 1 then function C:get(k) return self.v + k end
  elseif kind == 2 then function C:get(k) return self.v * k end
  elseif kind == 3 then C.get = math.max
  elseif kind == 4 then C.get = setmetatable({}, {__call = function(_, self, k) return self.v - k end})
  elseif kind == 5 then C.__index = function(t, name) return function(self, k) return name .. k end end
  elseif kind == 6 then setmetatable(C, {__index = {get = function(self, k) return self.v // k end}})
  end
  return C
end

local function sum(o, n)
  local s = 0
  for i = 1, n do s = s + o:get(i) % 7 end
  return s
end
local function run(sum, kinds, turns, n)
  for i = 1, turns do
    local kind = kinds[(i - 1) % #kinds + 1]
    local ok, r = pcall(sum, class(kind).new(i), n)
    if i % 11 < 2 or i > turns - 3 then print(kind, ok, ok and r or tostring(r):gsub("0x%x+", "")) end
  end
end
local function again(f)  -- (a function with regions of its own)
  return load(string.dump(f))
end
for _, kinds in ipairs {{1}, {1, 2}, {1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 6}, {1, 6}, {4, 1}, {5}, {1, 5}, {3}, {1, 3}, {1, 7}} do
  local f = again(sum)
  debug.setupvalue(f, 1, _ENV)
  print(#kinds, kinds[1]); run(f, kinds, 60, 100)
end

-- the metatable's '__index' changes, or the object gets the method itself
local A, B = class(1), class(2)
local f = again(sum)
for i = 1, 200 do
  local C = class(1)
  local o = C.new(i)
  if i % 50 == 0 then o.get = B.get elseif i % 70 == 0 then C.__index = B elseif i % 90 == 0 then C.get = nil end
  local ok, r = pcall(f, o, 50)
  if i % 10 == 0 then print(i, ok, ok and r) end
end

-- objects from a list that the function itself fills
local function balls(C, n)
  local t, s = {}, 0
  for i = 1, n do t[i] = C.new(i) end
  for _ = 1, 3 do
    for i = 1, #t do local b = t[i]; if b:get(i) % 3 == 0 then s = s + b.v end end
  end
  return s
end
for i = 1, 300 do
  local C = i % 100 < 98 and A or i % 2 == 0 and B or class(1)
  local s = balls(C, 20)
  if i % 25 == 0 or i % 100 > 97 then print(i, s) end
end
for i = 1, 60 do local s = balls(class(i % 13 == 0 and 2 or 1), 30); if i % 6 == 0 then print(i, s) end end

-- fields of such objects
local function fields(n, odd)
  local t, s = {}, 0
  for i = 1, n do t[i] = i % 5 == odd and {b = i, a = 1} or {a = i, b = 2} end
  for i = 1, #t do local e = t[i]; s = s + e.a * 3 + e.b; e.a = s % 5 end
  return s
end
for i = 1, 300 do local s = fields(20, i > 200 and 3 or 7); if i % 20 == 0 then print(s) end end
