-- methods of objects with too many fields for a layout number (more than 16); objects
-- of both sizes that have the method's name themselves, first with nil
local C = {}
C.__index = C
local function new (k, n)
  local o = setmetatable({}, C)
  for i = 1, n do o["f" .. i] = i * k end
  return o
end
local code = [[
  local new, C, n = ...
  local function run (o, n)
    local s = 0
    for i = 1, n do s = s + o:get(i) end
    return s
  end
  local a, b = new(1, n), new(2, n)
  C.get = function (self, i) return self.f7 + i end
  b.get = 1
  b.get = nil  -- (it is still there)
  print(run(b, 300))
  b.get = function (_, i) return -i end
  print(run(b, 10), run(a, 10))
  b.get = nil
  C.get = function (self, i) return self.f8 * i end
  print(run(a, 10), run(b, 10))
]]
load(code)(new, C, 20)
load(code)(new, C, 8)
