-- holdout
-- train: callee_mutation late_metamethod monomorphic_to_mixed
local M = {}
-- After a stable prefix, change the assumptions made by a hot loop.
local function sum(a)
  local s = 0
  for i = 1, #a do
    s = s + a[i]
  end
  return s
end
local function array()
  local a = {}
  for i = 1, 256 do
    a[i] = i
  end
  return a
end
function M.integer_to_fraction()
  local a, s = array(), 0
  for i = 1, 300 do
    if i == 151 then
      a[117] = 0.25
    end
    s = s + sum(a)
  end
  return math.floor(s * 4)
end
function M.table_to_metatable()
  local t, s = { x = 11 }, 0
  local mt = { __index = { x = 13 } }
  for i = 1, 60000 do
    if i == 21000 then
      t.x = nil
      setmetatable(t, mt)
    end
    s = s + t.x
  end
  return s
end
function M.callee_mutation()
  local ops = { apply = math.abs }
  local s = 0
  for i = 1, 40000 do
    if i == 20333 then
      ops.apply = function(x)
        return x % 29
      end
    end
    s = s + ops.apply(-i)
  end
  return s
end
function M.rare_errors()
  local count = 0
  local function work(i)
    if i % 4999 == 0 then
      error(i, 0)
    end
    count = count + 1
    return i
  end
  local s = 0
  for i = 1, 30000 do
    local ok, x = pcall(work, i)
    if ok then
      s = s + x
    end
  end
  assert(count == 29994)
  return s
end
function M.key_migration()
  local a, s = array(), 0
  for i = 1, 20000 do
    if i % 100 == 0 then
      a[256 + i] = i
    end
    local k = i % 256 + 1
    s = s + a[k]
  end
  return s + a[256]
end
function M.rare_exit()
  local function find(a, v)
    for i = 1, #a do
      if a[i] == v then
        return i
      end
    end
    return 0
  end
  local a, s = array(), 0
  for j = 1, 600 do
    s = s + find(a, j % 37 == 0 and j % 255 or -1)
  end
  return s
end
function M.monomorphic_to_mixed()
  local a = {}
  for i = 1, 500 do
    a[i] = { x = i }
  end
  local s = 0
  for r = 1, 100 do
    if r == 51 then
      for i = 1, 500, 3 do
        a[i] = { y = i, x = -1 }
      end
    end
    for i, v in ipairs(a) do
      s = s + (v.y or v.x) * r + v.x
    end
  end
  return s
end
function M.closure_retention()
  local t = {}
  local function capture(v)
    local n = v
    return function()
      n = n + 1
      return n
    end
  end
  for i = 1, 5000 do
    local f = capture(i)
    if i % 37 == 0 then
      t[#t + 1] = f
    end
  end
  collectgarbage("collect")
  local s = 0
  for i, f in ipairs(t) do
    s = s + i * f()
  end
  return s
end
function M.late_metamethod()
  local a, s = array(), 0
  local m = {
    __add = function(x, y)
      return x + y.v
    end,
  }
  for i = 1, 240 do
    if i == 120 then
      a[203] = setmetatable({ v = 100 }, m)
    end
    s = s + sum(a)
  end
  return s
end
function M.return_arity()
  local function get(i)
    if i % 1001 == 0 then
      return i, 5
    end
    return i
  end
  local s = 0
  for i = 1, 40000 do
    local a, b = get(i)
    s = s + a + (b or 1)
  end
  return s
end
function M.changes_after_yield()
  local p = { step = 2 }
  local function run()
    local s = 0
    for i = 1, 50000 do
      if i % 500 == 0 then
        coroutine.yield(i)
      end
      s = s + p.step
    end
    return s
  end
  local f = coroutine.wrap(run)
  for j = 1, 100 do
    assert(f() == j * 500)
    p.step = j % 3
  end
  return f()
end
return M
