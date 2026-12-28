-- a table made in the same function that is two operands of one instruction or call: when
-- it has to be a real table for one of them, the other is that table, too
local tests = {
  meta = function (k) local x = {a = k}; setmetatable(x, x); return getmetatable(x) == x end,
  metaret = function (k) local x = {}; local y = setmetatable(x, x); return y == x and getmetatable(y) == y end,
  index = function (k) local x = {a = k}; x.__index = x; setmetatable(x, x)
    return getmetatable(x) == x and x.a == k end,
  insert = function (k) local x = {k}; table.insert(x, x); return x[2] == x end,
  field = function (k) local x = {a = k}; x.me = x; return x.me == x and x.me.a == k end,
  item = function (k) local x = {k}; x[2] = x; return x[2] == x and x[2][1] == k end,
  key = function (k) local x = {a = k}; x[x] = k; return x[x] == k and next({[x] = 1}) == x end,
  both = function (k) local x = {a = k}; x[x] = x; return x[x] == x end,
  rawset = function (k) local x = {a = k}; rawset(x, x, x); return rawget(x, x) == x end,
  rawset2 = function (k) local x = {a = k}; rawset(x, "b", x); return rawget(x, "b") == x end,
  rawequal = function (k) local x = {a = k}; return rawequal(x, x) and not rawequal(x, {a = k}) end,
  equal = function (k) local x = {a = k}; return x == x end,
  equal2 = function (k)
    local x = setmetatable({a = k}, {__eq = function () return false end})
    return x == x and x ~= setmetatable({a = k}, getmetatable(x)) end,
  list = function (k) local x = {a = k}; local l = {x, x, y = x}; return l[1] == l[2] and l.y == x end,
  move = function (k) local x = {k, k + 1}; table.move(x, 1, 2, 2, x); return x[3] == k + 1 and x[2] == k end,
  unpack = function (k) local x = {k}; local a, b = table.unpack({x, x}); return a == b and a[1] == k end,
  add = function (k)
    local x = {a = k}
    x = setmetatable(x, {__add = function (p, q) return rawequal(p, q) and p.a + q.a end})
    return x + x == 2 * k end,
  concat = function (k)
    local x = setmetatable({a = k}, {__concat = function (p, q) return rawequal(p, q) end})
    return x .. x end,
  call = function (k)
    local x = setmetatable({a = k}, {__call = function (p, q) return rawequal(p, q) end})
    return x(x) end,
  select = function (k) local x = {a = k}; return select(2, x, x) == x end,
}
local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
  local f, n = tests[name], 0
  for i = 1, 2500 do
    local r = f(i)
    if r == true then n = n + 1 end
  end
  print(name, n)
end
-- one that its metatable or the other operand of '==' holds, at once or by another object
local mt = {__eq = function (a, b) (a.p or b.p).v = -5; return (a.p and b or a).v == -5 end}
local more = {
  held = function (k) local x = {a = k}; local y = {p = x}; setmetatable(x, y)
    return getmetatable(x) == y and y.p == x end,
  deeper = function (k) local x = {a = k}; local y = {p = {q = x}}; setmetatable(x, y)
    return getmetatable(x) == y and y.p.q == x and x.a == k end,
  equal = function (k) local y = setmetatable({v = k}, mt); return setmetatable({p = y}, mt) == y end,
  equal2 = function (k) local y = setmetatable({v = k}, mt); return y == setmetatable({p = y}, mt) end,
  equal3 = function (k) local y = {v = k}; return setmetatable({p = y}, mt) == y end,
}
for _, name in ipairs{"held", "deeper", "equal", "equal2", "equal3"} do
  local f, n = more[name], 0
  for i = 1, 2500 do if f(i) then n = n + 1 end end
  print(name, n)
end
