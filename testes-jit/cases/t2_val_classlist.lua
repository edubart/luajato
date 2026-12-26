-- 'ipairs' over lists that have a class: the item after the last one comes from there, or not
local HOT = 150
local function sum (t)
  local s, n = 0, 0
  for i, v in ipairs(t) do s = s + v * i; n = i end
  return s, n
end
local function list (n, mt)
  local t = {}
  for i = 1, n do t[i] = i * 0.5 end
  return setmetatable(t, mt)
end
local Base = {name = "base"}
local List = setmetatable({n = 1}, {__index = Base})
local mt = {__index = List}
local l = list(20, mt)
for _ = 1, HOT do sum(l) end
print(sum(l))
List[21] = 4; print(sum(l))                      -- (one item more, by the class)
for _ = 1, HOT do sum(l) end
print(sum(l))
List[21] = nil; Base[21] = 8; print(sum(l))      -- (by the class of the class)
Base[22] = 1; Base[21] = nil; print(sum(l))
Base[22] = nil
for _ = 1, HOT do sum(l) end
mt.__index = function (_, k) return k < 25 and k or nil end
print(sum(l))
for _ = 1, HOT do sum(l) end
print(sum(l))
mt.__index = List; print(sum(l))
mt.__index = nil; print(sum(l))
local loop = {}; setmetatable(loop, {__index = loop})
print(pcall(sum, list(20, {__index = loop})))
print(pcall(sum, list(20, {__index = 5})))
-- changes while the loop runs
local function change (t, at, f)
  local n = 0
  for i, v in ipairs(t) do
    if i == at then f(t) end
    n = n + v
  end
  return n
end
local function none () end
for _, f in ipairs {
  function () List[21] = 100 end,
  function () List[21] = nil; Base[21] = 50 end,
  function () Base[21] = nil end,
  function (t) setmetatable(t, {__index = {[21] = 7}}) end,
  function (t) rawset(mt, "__index", {[21] = 9}); setmetatable(t, mt) end,
  function (t) mt.__index = List; t[21] = 3 end,
  function (t) t[21] = nil end,
  function (t) t[10] = nil end,
} do
  for _ = 1, HOT do change(l, 5, none) end
  print(change(l, 5, f), change(l, 21, none), change(l, 5, none))
end
local function inloop (t, c, k, v)               -- (without a call)
  local n = 0
  for i, x in ipairs(t) do
    if i == 7 then c[k] = v end
    n = n + x
  end
  return n
end
l = list(20, mt)
for _ = 1, HOT do inloop(l, Base, "other", 1) end
print(inloop(l, List, 21, 5), inloop(l, List, 21, nil), inloop(l, mt, "__index", {[21] = 6}))
print(inloop(l, mt, "__index", List), inloop(l, Base, 21, 11), inloop(l, Base, 21, false or nil))
