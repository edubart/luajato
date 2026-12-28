-- Region compiler: two ways meet before a call that takes open values: on one
-- the values are known, on the other a call left them on the stack.  And a
-- coroutine.yield on a way that was rare when the region was made.

local unpack = table.unpack

-- one callee gives a number of values that is known, others don't
local function one (t) return t[1] end
local function all (t) return unpack(t) end
local function none () end
local function deep (t) return all(t) end
local count = function (...) return select("#", ...), ... end

local function run (f, t, n)
  local s, k = 0, 0
  for i = 1, n do
    local c, a, b = count(i, f(t, i))
    s = s + c; k = k + (a or 0) + (b or 0)
  end
  return s, k
end

local lists = {{1}, {1, 2}, {1, 2, 3}, {}}
for round = 1, 4 do
  for _, f in ipairs{one, all, none, deep, unpack} do
    for i, t in ipairs(lists) do
      if #t > 0 or f ~= one then print(round, i, run(f, t, 60)) end
    end
  end
end

-- the callee changes from turn to turn, also with an 'and' before the call
local fs = {one, all, deep, none, all, one, unpack}
local function mixed (n)
  local s = 0
  for i = 1, n do
    local t = lists[i % 3 + 1]
    local f = fs[i % #fs + 1]
    s = s + count(f(t))
    s = s + count(i % 5 == 0 and all or one, f(t))
    s = s + math.max(0, (count(f(t))))
  end
  return s
end
for _ = 1, 6 do print(mixed(150)) end

-- an interpreter: methods of several classes, some inlined and some not
local function class (eval)
  local c = {eval = eval}; c.__index = c
  return function (...) return setmetatable({...}, c) end
end
local Lit = class(function (n) return n[1] end)
local Name = class(function (n, env) return env[n[1]] end)
local Two = class(function (n) return n[1], n[2] end)
local None = class(function () end)
local Bin = class(function (n, env)
  return n[1](n[2]:eval(env), n[3]:eval(env))
end)
local If = class(function (n, env)
  if n[1]:eval(env) then return n[2]:eval(env) end
  if n[3] then return n[3]:eval(env) end
end)
local function add (a, b, c) return a + (b or 100) + (c or 0) end
local function less (a, b) return a < b end
local function sub (a, b) return a - b end
local env = {x = 1, y = 2.5}
local tree = Bin(add, Bin(sub, Name"x", Bin(add, Lit(3), Name"y")),
                 If(Bin(less, Name"x", Lit(20)), Bin(add, Lit(1), Two(5, 7)),
                    Bin(add, Name"x", None())))
local s = 0
for i = 1, 400 do env.x = i % 40; s = s + tree:eval(env) end
print(s)

-- a loop that yields only now and then, then at each turn
local function eater (want)
  local have, others = 0, 0
  while have < want do
    local ev, n = coroutine.yield(have)
    if ev == "add" then have = have + n else others = others + 1 end
  end
  return "done", have, others
end
for round = 1, 5 do
  local co = coroutine.wrap(eater)
  local r = {co(120)}
  local i = 0
  while r[1] ~= "done" do
    i = i + 1
    if i % (round + 1) == 0 then r = {co("skip")} else r = {co("add", i % 3)} end
  end
  print(round, i, r[2], r[3])
end
local function rare (n, k)
  local s = 0
  for i = 1, n do
    if i % k == 0 then s = s + coroutine.yield(s, i) end
    s = s + i
  end
  return s
end
for _, k in ipairs{100, 37, 3, 1} do
  local co, s = coroutine.create(rare), 0
  local ok, a, b = coroutine.resume(co, 400, k)
  while coroutine.status(co) ~= "dead" do
    s = s + b
    ok, a, b = coroutine.resume(co, b)
  end
  print(k, ok, a, b, s)
end
