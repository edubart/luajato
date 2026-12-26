-- train
local M = {}
local function add(x, y)
  return x + y
end
local function sub(x, y)
  return x - y
end
local function apply(f, ...)
  return f(...)
end
local function split(x)
  return x % 97, math.floor(x / 97), x % 2
end
function M.direct()
  local s = 0
  for i = 1, 50000 do
    s = add(s, i)
  end
  return s
end
function M.indirect()
  local s = 0
  for i = 1, 50000 do
    s = apply(i % 3 == 0 and add or sub, s, i)
  end
  return s
end
function M.partial()
  local function bind(x)
    return function(y)
      return x + y
    end
  end
  local s = 0
  for i = 1, 18000 do
    s = s + bind(i)(i % 113)
  end
  return s
end
function M.tail()
  local function rec(n, a)
    if n <= 0 then
      return a
    end
    return rec(n - 1, a + n % 5)
  end
  return rec(50000, 0)
end
function M.mutual()
  local even, odd
  function even(n)
    if n == 0 then
      return true
    end
    return odd(n - 1)
  end
  function odd(n)
    if n == 0 then
      return false
    end
    return even(n - 1)
  end
  local s = 0
  for i = 1, 500 do
    if even(i) then
      s = s + i
    end
  end
  return s
end
function M.multiple_results()
  local s = 0
  for i = 1, 30000 do
    local a, b, c = split(i)
    s = s + a * b + c
  end
  return s
end
function M.adjust_results()
  local s = 0
  for i = 1, 32000 do
    local a, b, c, d = split(i)
    s = s + a + (d or b) - c
  end
  return s
end
function M.select_fold()
  local function fold(...)
    local s = 0
    for i = 1, select("#", ...) do
      s = s + (select(i, ...) or 0)
    end
    return s
  end
  local n = 0
  for i = 1, 7000 do
    n = n + fold(1, i, 3, nil, 5, 6, nil, i)
  end
  return n
end
function M.unpack_range()
  local a = {}
  for i = 1, 200 do
    a[i] = i
  end
  local unpack = table.unpack or unpack
  local function sum(a, b, c, d, e)
    return a + b + c + d + e
  end
  local s = 0
  for i = 1, 20000 do
    local k = i % 190 + 1
    s = s + sum(unpack(a, k, k + 4))
  end
  return s
end
function M.shared_upvalue()
  local x = 0
  local function push(i)
    x = x + i
  end
  local function drain()
    local y = x
    x = 0
    return y
  end
  local n = 0
  for i = 1, 40000 do
    push(i)
    if i % 8 == 0 then
      n = n + drain()
    end
  end
  return n
end
function M.closed_loop_variables()
  local a = {}
  for i = 1, 5000 do
    local count = i
    a[i] = function(x)
      count = count + x
      return count
    end
  end
  local s = 0
  for j = 1, 6 do
    for i, f in ipairs(a) do
      s = s + f(j)
    end
  end
  return s
end
function M.church()
  local function twice(f)
    return function(x)
      return f(f(x))
    end
  end
  local f = function(x)
    return x + 3
  end
  for i = 1, 15 do
    f = twice(f)
  end
  return f(1)
end
function M.fixpoint()
  local function fix(f)
    return f(function(...)
      return fix(f)(...)
    end)
  end
  local fact = fix(function(f)
    return function(x)
      if x == 0 then
        return 1
      end
      return x * f(x - 1)
    end
  end)
  local s = 0
  for i = 1, 1000 do
    s = s + fact(i % 11)
  end
  return s
end
function M.continuation()
  local function sum(n, k)
    if n == 0 then
      return k(0)
    end
    return sum(n - 1, function(x)
      return k(x + n)
    end)
  end
  local s = 0
  for i = 1, 100 do
    s = s + sum(i, function(x)
      return x
    end)
  end
  return s
end
function M.protected_success()
  local s = 0
  for i = 1, 20000 do
    local ok, v = pcall(add, i, 1)
    assert(ok)
    s = s + v
  end
  return s
end
function M.protected_error()
  local function f(x)
    if x % 11 == 0 then
      error(x, 0)
    end
    return x
  end
  local s = 0
  for i = 1, 15000 do
    local ok, v = pcall(f, i)
    s = s + (ok and v or -v)
  end
  return s
end
function M.nested_handler()
  local function handle(e)
    return e.value
  end
  local function fail(i)
    error({ value = i }, 0)
  end
  local s = 0
  for i = 1, 3000 do
    local ok, x = xpcall(function()
      fail(i)
    end, handle)
    assert(not ok)
    s = s + x
  end
  return s
end
return M
