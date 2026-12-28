-- a class that gets new keys once: the region goes by it as it is then, and only a class
-- that goes on changing is asked by name
local C = {}; C.__index = C
function C:get (i) return self.x * i end
local o = setmetatable({x = 0.5}, C)
local function run (n, o)
  local s = 0.0
  for i = 1, n do s = s + o:get(i) end
  return s
end
local function grow (from) for q = from, from + 20 do C["grown" .. q] = q end end
for _ = 1, 300 do run(50, o) end
print(run(50, o))
grow(1)
for _ = 1, 300 do run(50, o) end
print(run(50, o))
function C:get (i) return self.x + i end         -- (another function, too)
for _ = 1, 300 do run(50, o) end
print(run(50, o))
for k = 1, 5 do                                  -- (again and again)
  grow(100 * k)
  for _ = 1, 100 do run(50, o) end
  print(run(50, o))
end
local D = {}; D.__index = D
function D:get (i) return i // 3 end
local d = setmetatable({}, D)
for k = 1, 100 do run(20, k % 2 == 0 and o or d) end
C.get = nil; D.get = nil
print(pcall(run, 3, o)); print(pcall(run, 3, d))
