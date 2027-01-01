-- functions that raise an error in each turn stay as calls, or each would leave the region;
-- those that rarely do, also by a tail call or by one of two methods, are inlined
-- decide: rejected 0; entries 10133; deopts 4;
local function handler (m) return m.n end
local function fail (i) error({n = i}, 0) end
local function outer (i) local x = i + 1; fail(x) end
local function some (i) if i % 1000 == 0 then error({n = i}, 0) end return i end
local s, bad = 0, 0
for i = 1, 5000 do
  local ok, x = xpcall(outer, handler, i)
  local ok2, y = pcall(fail, i)
  if not ok and not ok2 then s = s + x + y.n end
end
for i = 1, 5000 do
  local ok, x = xpcall(some, handler, i)
  if not ok then bad = bad + 1 end
  s = s + x
end
local function tail (i) if i % 1000 == 0 then return fail(i) end return i end
local A = {get = function (o) return o.n end}; A.__index = A
local B = {get = function (o) error(o, 0) end}; B.__index = B
local function get (o) return o:get() end
local os = {}
for i = 1, 100 do os[i] = setmetatable({n = i}, i == 50 and B or A) end
for i = 1, 5000 do
  local ok, x = pcall(tail, i)
  if ok then s = s + x end
end
for i = 1, 5000 do
  local ok, x = pcall(get, os[i % 100 + 1])
  if ok then s = s + x else bad = bad + x.n end
end
for i = 1, 5000 do
  s = s + i % 7
  if i % 1000 == 0 then s = s + select(2, pcall(fail, i)).n end
end
print(s, bad)
