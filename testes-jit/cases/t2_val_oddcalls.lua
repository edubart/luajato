-- calls, comparisons and operators in forms that other cases do not have
local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(...) end
  print(name, r)
end
local function err (f, ...)
  local ok, m = pcall(f, ...)
  return tostring(ok) .. ":" .. tostring(m)
end

-- select
run("select", function (n)
  local function count (...) return select("#", ...) end
  local function at (k, ...) return (select(k, ...)) end
  local function all (...) local s = 0; for i = 1, select("#", ...) do s = s * 3 + (select(i, ...) or 7) end return s end
  local s = 0
  for i = 1, n do
    s = s + count(i, nil) + count() + at(1, i) + at(2, 4, i) + at(-1, 1, i) + at(-2, i, 1)
    s = s + (at(3, 1, 2) or 5) + all(1, i, 3) + all(nil, 2) + all()
    s = s + select(2, 9, i) + (select(-1, i, 2))
  end
  return s
end, 20)
for _, k in ipairs{0, -3, "#x", "2", 1.5} do
  run("select " .. k, function (n)
    local function at (...) return (select(k, ...)) end
    local r
    for i = 1, n do r = err(at, i, 5) end
    return r
  end, 20)
end
run("select 0", function (n)
  local r
  for i = 1, n do r = err(function (...) return (select(0, ...)) end, i) end
  return r
end, 20)

-- fewer or more arguments than parameters, in calls and tail calls of itself and others
local function fewer (n, a, b)
  if n == 0 then return (a or 100) + (b or 1000) end
  if n % 3 == 0 then return fewer(n - 1, 1) end
  if n % 3 == 1 then return fewer(n - 1) end
  return fewer(n - 1, 2, 3, 4)
end
local function deeper (n, a, b)
  if n == 0 then return (a or 100) + (b or 1000) end
  if n % 3 == 0 then return 1 + deeper(n - 1, 1) end
  if n % 3 == 1 then return 1 + deeper(n - 1) end
  return 1 + deeper(n - 1, 2, 3, 4)
end
run("arguments", function (n)
  local s = 0
  for i = 1, n do s = s + fewer(i) + deeper(i, 5) + fewer(i % 2, i) end
  return s
end, 20)
local function rest (n, ...)
  if n == 0 then return select("#", ...) end
  if n % 2 == 0 then return rest(n - 1) end
  return rest(n - 1, n, ...)
end
run("varargs", function (n) local s = 0; for i = 0, n do s = s + rest(i, 1, 2) end return s end, 20)

-- closures of one function that call each other
local function maker (name)
  local other
  local function f (n, s)
    if n == 0 then return s .. name end
    return other(n - 1, #s < 9 and s .. name or s)
  end
  return f, function (g) other = g end
end
local f, setf = maker("f"); local g, setg = maker("g"); setf(g); setg(f)
run("one function", function (n) local r; for i = 1, n do r = f(i % 12, "") end return r end, 23)
setf(f)
run("itself", function (n) local r; for i = 1, n do r = f(i % 12, "") end return r end, 23)
local add = {}
for i = 1, 3 do add[i] = function (n, s) if n == 0 then return s end return add[n % 3 + 1](n - 1, s + i) end end
run("three", function (n) local r = 0; for i = 1, n do r = r + add[1](i, 0) end return r end, 23)

-- metamethods with other numbers of parameters
local mt = {}
mt.__index = function (...) return select("#", ...) end
mt.__add = function (...) return select("#", ...) end
mt.__call = function (self, ...) return select("#", ...), ... end
mt.__lt = function (a, b) return math.type(a) == "float" or math.type(b) == "float" end
mt.__le = function (a) return math.type(a) == "integer" end
mt.__concat = function (a, b) return type(a) .. type(b) end
mt.__unm = function (a, b) return rawequal(a, b) and 1 or 2 end
mt.__len = function (a, b) return b == nil and 3 or rawequal(a, b) and 4 or 5 end
mt.__eq = function (a, b) return a.k == b.k end
run("metamethods", function (n)
  local s = ""
  for i = 1, n do
    local o = setmetatable({}, mt)
    s = o.x .. (o + 1) .. (1 + o) .. o() .. o(1, nil) .. (o(5) + 0) .. -o .. #o
    s = s .. tostring(o < 1) .. tostring(o < 1.0) .. tostring(1.0 < o) .. tostring(2 < o)
    s = s .. tostring(o <= 1) .. tostring(1 <= o) .. tostring(1.0 <= o) .. tostring(o >= 1)
    s = s .. (o .. "x") .. ("x" .. o) .. (1 .. o) .. (o .. o) .. ("a" .. "b" .. o)
  end
  return s
end, 20)
local plain = setmetatable({}, {})
run("equal", function (n)
  local c = 0
  for i = 1, n do
    local a, b = setmetatable({}, mt), setmetatable({}, mt)
    local d = setmetatable({}, {__eq = function () return false end})
    if a == b then c = c + 1 end
    if a ~= b then c = c + 100 end
    if a == d then c = c + 10000 end  -- the first one's
    if d == a then c = c + 1000000 end
    if a == plain then c = c + 3 end
    if plain == d then c = c + 5 end
    if plain == a then c = c + 7 end
    if a == nil or a == 1 or a == "a" then c = c + 11 end
  end
  return c
end, 20)

-- what is compared, and with what: nil, strings, numbers that are none
local vals = {1, 2.5, "x", "10", false, 0/0, {}, print}
run("compare", function (n)
  local c = 0
  for i = 1, n do
    local x, y = vals[i % 8 + 1], vals[i % 7 + 1]
    if x == y then c = c + 1 end
    if x ~= x then c = c + 10 end
    if type(x) == "number" then c = c + 100; if x < 2 then c = c + 1 end end
    if type(x) == "nil" or type(x) == "table" then c = c + 1000 end
    if type(y) == "integer" or type(x) == "userdata" then c = c + 1e6 end
    if type(y) == type(x) then c = c + 1e4 end
    if math.type(x) == "float" then c = c + 1e5 end
    if rawequal(x, y) then c = c + 3 end
  end
  return c
end, 56)
for _, p in ipairs{"x < nil", "nil < x", "x < 'a'", "x <= {}", "x + {}", "x .. nil", "#x", "-{}", "x.a.b",
                   "x()", "x:m()", "x < 1.5", "'a' < x"} do
  local h = load("local x = ... ; return " .. p)
  run(p, function (n) local r; for i = 1, n do r = err(h, i) end return r end, 20)
  run(p, function (n) local r; for i = 1, n do r = err(h, "s") end return r end, 20)
end
run("strings", function (n)
  local s = 0
  for i = 1, n do
    local a, b = "10", " 0x10 "
    s = s + a + b * 2 - a // 3 + a % 7 + -b + 2 ^ a
  end
  return s
end, 20)

-- pcall in other places
local function fail (x) if x % 2 == 0 then error("e" .. x, 0) end return x, x end
run("pcall", function (n)
  local function tail (x) return pcall(fail, x) end
  local function nested (x) return pcall(pcall, fail, x) end
  local s = ""
  for i = 1, n do
    local a, b, c = tail(i)
    local d, e, f = nested(i)
    s = tostring(a) .. tostring(b) .. tostring(c) .. tostring(d) .. tostring(e) .. tostring(f)
        .. select("#", pcall(fail, i)) .. tostring(pcall(error))
    if i % 2 == 0 then s = s .. "|" end
  end
  return s .. err(pcall)
end, 21)
