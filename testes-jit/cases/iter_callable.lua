-- Generic loops whose iterator is a table with '__call': one object, one made for the loop, others
-- by turns, a '__call' that changes, that is a C function, a table itself or none, that yields,
-- raises an error or looks at the stack.
-- threshold: 200
-- decide: compiled 16, rejected 0
local setmetatable, getmetatable = setmetatable, getmetatable
local function step (last, i)
  if i < last then return i + 1, i * 2 end
end
local mt = {__call = function (self, last, i) self.n = self.n + 1 return self.gen(last, i) end}
local function new (gen) return setmetatable({gen = gen, n = 0}, mt) end
local function loop (it, last, from)
  local s = 0
  for i, x in it, last, from do s = s + i * x end
  return s
end
local function made (last)
  local s = 0
  for i, x in new(step), last, 0 do s = s + i - x end
  return s
end
local function broken (it, last)
  local s = 0
  for i, x, none in it, last, 0 do
    if i == last - 1 then s = s + x break end
    if none ~= nil then s = -1 end
  end
  return s
end
local function nested (it, last)
  local s = 0
  for i in it, last, 0 do for j in it, i % 4, 0 do s = s + i * j end end
  return s
end
local it = new(step)
for r = 1, 40 do
  local a, b, c, d = loop(it, 50 + r, r), made(r), broken(it, r + 9), nested(it, r)
  if r % 10 == 0 then print(a, b, c, d, it.n) end
end
-- functions and tables by turns, and other classes
local down = setmetatable({}, {__call = function (_, last, i) if i > last then return i - 1, "7" end end})
for r = 1, 40 do
  local a = loop(r % 3 == 0 and step or it, 60, 0)
  local b = loop(r % 5 == 0 and down or it, r % 5 == 0 and -60 or 60, 0)
  if r % 13 == 0 or r % 5 == 0 then print(a, b, it.n) end
end
-- '__call' changes in a turn
local function changing (at, to)
  local my = {__call = mt.__call}
  local o = setmetatable({gen = step, n = 0}, my)
  local s = 0
  for i, x in o, 90, 0 do
    s = s + x
    if i == at then my.__call = to end
  end
  return s, o.n
end
local callable = setmetatable({}, {__call = function (_, o, last, i) o.n = o.n - 1 return step(last, i) end})
for r = 1, 24 do
  local a, b = changing(100, nil)
  local c, d = changing(40, function (o, last, i) return step(last, i + 1) end)
  local e, f = changing(40, callable)
  local g, h = pcall(changing, 40, nil)
  if r % 8 == 0 then print(a, b, c, d, e, f, g, h) end
end
-- C functions: 'rawget' ends at once, 'next' gets three arguments
local viac = setmetatable({}, {__call = select})
local function cloop (o, a) local n = 0 for i in o, a, 1 do n = n + 1 if n > 70 then break end end return n end
for r = 1, 6 do print(pcall(cloop, setmetatable({5, 6, 7}, {__call = rawget}), 2), (pcall(cloop, viac, 1))) end
-- errors, tracebacks and coroutines
local function bad (at)
  local o = setmetatable({}, {__call = function (o, last, i)
    if i == at then error("at " .. i) end
    if i == at - 1 and at % 2 == 0 then local x = nil; return x.y end
    return step(last, i)
  end})
  local s = 0
  for i in o, 80, 0 do s = s + i end
  return s
end
for r = 60, 100, 5 do print(pcall(bad, r)) end
local seen
local looks = setmetatable({}, {__call = function (_, last, i)
  if i == 70 then seen = debug.traceback("x", 1) end
  return step(last, i)
end})
for r = 1, 10 do loop(looks, 80, 0) end
print((seen:gsub("0x%x+", "")))
local yields = setmetatable({}, {__call = function (_, last, i)
  if i % 25 == 0 then coroutine.yield(i) end
  return step(last, i)
end})
for r = 1, 10 do
  local co = coroutine.wrap(function () return "end", loop(yields, 80, 0) end)
  local out = {}
  repeat local a, b = co(); out[#out + 1] = tostring(a) .. tostring(b) until a == "end"
  if r > 8 then print(table.concat(out, " ")) end
end
