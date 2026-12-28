-- tier 2: methods of a class three and more tables away, of one object and of many; then the
-- classes on the way get that method, lose it, or another parent
local function class (parent)
  local c = setmetatable({}, parent)
  c.__index = c
  return c
end
local A = class(nil)
function A:get () return self.v or 1 end
function A:kind () return 1 end
local B = class(A)
local C = class(B)
local D = class(C)
function D:own () return self:get() + 1 end
local one = setmetatable({}, D)
local list = {}
for i = 1, 60 do list[i] = setmetatable({v = i, [i % 3] = i}, i % 20 == 0 and C or D) end

local function run (n)
  local s = 0
  for i = 1, n do
    s = s + one:get() + one:own() + list[i % 60 + 1]:get() + list[i % 7 + 1]:kind()
  end
  return s
end
print(run(100), run(2000))
function B:kind () return 100 end;  print(run(2000))
function C:get () return 1000 end;  print(run(2000))
C.get = nil;                        print(run(2000))
B.kind = nil;                       print(run(2000))
one.get = function () return 7 end; print(run(2000))
one.get = nil;                      print(run(2000))
setmetatable(C, {__index = function (t, k) return A[k] end}); print(run(2000))
setmetatable(C, setmetatable({__index = {get = function () return 3 end, kind = function () return 4 end}}, B))
print(run(2000))
setmetatable(C, B); A.get = function () return 0 end; print(run(2000))
A.kind = print and math.type;       print(pcall(run, 20))
A.kind = nil;                       print((pcall(run, 20)))
