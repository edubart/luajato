-- Regions: a method of a parent class, and what changes after the way to it was seen: the class
-- gets one of its own, another parent, or the parent another method
local function class (base) local c = {}; c.__index = c; return setmetatable(c, {__index = base}) end
local function try (name, change)
  local Base, Other = class(), class()
  function Base:val (x) return self.v + x end
  function Other:val (x) return self.v * 100 + x end
  local C = class(Base)
  function C:own () return self.v end
  C.name = "C"  -- (4 nodes, one is free: a new key there frees none)
  local l = {}
  for i = 1, 20 do l[i] = setmetatable({v = i}, C) end
  local f = load[[local l = ...; local s = 0.0
    for i = 1, #l do s = s * 0.5 + l[i]:val(i) end return s]]
  local a
  for i = 1, 40 do a = f(l) end
  change(C, Base, Other)
  print(name, a, pcall(f, l)); print(pcall(f, l))
end
try("nothing", function () end)
try("own", function (C) function C:val (x) return self.v - x end end)
try("own by rawset", function (C) rawset(C, "val", function (self, x) return self.v - 2 * x end) end)
try("other parent", function (C, _, O) setmetatable(C, {__index = O}) end)
try("other parent, same metatable", function (C, _, O) getmetatable(C).__index = O end)
try("no parent", function (C) setmetatable(C, nil) end)
try("another method", function (_, B, O) B.val = O.val end)
try("no method", function (_, B) B.val = nil end)
try("other class", function (C, _, O) C.__index = O end)
try("more fields", function (C) for i = 1, 30 do C["x" .. i] = i end end)

-- the class gets another metatable, the first parent another method meanwhile, and the
-- class its metatable back
do
  local function one (o) return 1 end
  local P, Q = {m = one}, {m = one}
  local K, M = {__index = P}, {__index = Q}
  local C = setmetatable({name = "C"}, K); C.__index = C
  local o = setmetatable({}, C)
  local function run (o) local s = 0; for i = 1, 100 do s = s + o:m() end return s end
  for i = 1, 300 do run(o) end
  print(run(o))
  setmetatable(C, M); P.m = function (o) return 2 end
  for i = 1, 5 do run(o) end
  print(run(o))
  setmetatable(C, K); print(run(o))
end
