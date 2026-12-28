-- train 55
local M = {}
local mt = {
  __close = function(t, e)
    t.log[1] = t.log[1] * 3 + t.value + (e and 1 or 0)
  end,
}
function M.named_varargs()
  local function f(...a)
    local s = 0
    for i = 1, a.n do
      s = s + (a[i] or 0)
    end
    return s
  end
  local s = 0
  for i = 1, 15000 do
    s = s + f(i, nil, i, 2, 7)
  end
  return s
end
function M.mutate_varargs()
  local function f(...a)
    a[1] = a[1] + a[2]
    a.n = 2
    return ...
  end
  local s = 0
  for i = 1, 15000 do
    local x, y, z = f(i, 2, 3)
    assert(not z)
    s = s + x + y
  end
  return s
end
function M.escape_varargs()
  local function f(...a)
    return function(i)
      return a[i % a.n + 1]
    end
  end
  local s = 0
  for i = 1, 8000 do
    s = s + f(i, i * 2, i + 17)(i)
  end
  return s
end
function M.declared_global()
  global bench_total
  bench_total = 0
  for i = 1, 40000 do
    bench_total = bench_total + i
  end
  return bench_total
end
function M.const_binding()
  local k <const> = 31
  local n <const> = 65537
  local s = 0
  for i = 1, 50000 do
    s = (s * k + i) % n
  end
  return s
end
function M.environment()
  local f = assert(
    load("local s=0 for i=1,n do s=s+scale*i end return s", "trial", "t", { n = 40000, scale = 3 })
  )
  return f()
end
function M.close_order()
  local x = { 0 }
  local s = 0
  for i = 1, 4000 do
    x[1] = 0
    do
      local a <close> = setmetatable({ value = i, log = x }, mt)
      local b <close> = setmetatable({ value = 3, log = x }, mt)
    end
    assert(x[1] == i + 9)
    s = s + x[1]
  end
  return s
end
function M.close_error()
  local x = { 0 }
  local function fail(i)
    local guard <close> = setmetatable({ value = i, log = x }, mt)
    error(i)
  end
  local s = 0
  for i = 1, 1500 do
    x[1] = 0
    assert(not pcall(fail, i))
    s = s + x[1]
  end
  return s
end
function M.close_coroutine()
  local x = { 0 }
  local s = 0
  for i = 1, 1000 do
    x[1] = 0
    local c = coroutine.create(function()
      local g <close> = setmetatable({ value = i, log = x }, mt)
      coroutine.yield()
    end)
    assert(coroutine.resume(c))
    assert(coroutine.close(c))
    s = s + x[1]
  end
  return s
end
function M.iterator_close()
  local function step(n, i)
    if i < n then
      return i + 1
    end
  end
  local x = { 0 }
  local s = 0
  for i = 1, 2000 do
    x[1] = 0
    for j in step, 10, 0, setmetatable({ value = i, log = x }, mt) do
      if j == 5 then
        break
      end
    end
    s = s + x[1]
  end
  return s
end
function M.custom_pairs()
  local p = setmetatable({ n = 40000 }, {
    __pairs = function(t)
      return function(n, i)
        if i < n then
          return i + 1, i * i
        end
      end,
        t.n,
        0
    end,
  })
  local s = 0
  for i, v in pairs(p) do
    s = s + v - i
  end
  return s
end
function M.len_metamethod()
  local p = setmetatable({ n = 0 }, {
    __len = function(t)
      return t.n + 1
    end,
  })
  for i = 1, 32000 do
    p.n = #p
  end
  return p.n
end
function M.integer_metamethods()
  local p = setmetatable({ v = 3 }, {
    __idiv = function(a, b)
      return a // b.v
    end,
    __band = function(a, b)
      return a.v & b
    end,
  })
  local s = 0
  for i = 1, 30000 do
    s = s + i // p + (p & i)
  end
  return s
end
function M.table_create()
  local a = table.create(5000, 1024)
  for i = 1, 5000 do
    a[i] = i * 3
  end
  for i = 1, 1024 do
    a["v" .. i] = i
  end
  return #a + a.v1000 + a[120]
end
function M.gc_finalizers()
  local s = 0
  local mt = {
    __gc = function(t)
      s = s + t.i
    end,
  }
  local function fill()
    for i = 1, 2500 do
      setmetatable({ i = i }, mt)
    end
  end
  fill()
  collectgarbage("collect")
  collectgarbage("collect")
  assert(s == 3126250)
  return s
end
return M
