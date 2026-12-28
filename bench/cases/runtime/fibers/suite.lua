-- evaluation
local M = {}
local create, resume, yield, wrap =
  coroutine.create, coroutine.resume, coroutine.yield, coroutine.wrap
function M.ring()
  local t = {}
  for i = 1, 128 do
    t[i] = wrap(function(x)
      while true do
        x = yield(x + i)
      end
    end)
  end
  local n = 0
  for i = 1, 15000 do
    n = t[i % 128 + 1](n)
  end
  return n
end
function M.spawn()
  local s = 0
  for i = 1, 3000 do
    local c = create(function(x)
      return x + x
    end)
    local ok, v = resume(c, i)
    assert(ok and coroutine.status(c) == "dead")
    s = s + v
  end
  return s
end
function M.iterator()
  local function gen()
    for i = 1, 15000 do
      yield(i, i * i)
    end
  end
  local s = 0
  for i, v in wrap(gen) do
    s = s + v - i
  end
  return s
end
function M.bidirectional()
  local c = create(function()
    local x = 1
    while x do
      x = yield(x, -x)
    end
  end)
  local s = 0
  for i = 1, 10000 do
    local ok, x, y = resume(c, i)
    assert(ok and x == -y)
    s = s + x
  end
  return s
end
function M.pipeline()
  local source = wrap(function()
    for i = 1, 6000 do
      yield(i)
    end
  end)
  local filter = wrap(function()
    for n in source do
      if n % 3 == 0 then
        yield(n)
      end
    end
  end)
  local s = 0
  for n in filter do
    s = s + n
  end
  return s
end
function M.protected_yield()
  local f = wrap(function()
    for i = 1, 6000 do
      local ok, v = pcall(yield, i)
      assert(ok and v == i + 1)
    end
  end)
  local s = 0
  for i = 1, 6001 do
    s = s + (f(i) or 0)
  end
  return s
end
function M.tree_walk()
  local function walk(a, b)
    if a > b then
      return
    end
    local m = math.floor((a + b) / 2)
    walk(a, m - 1)
    yield(m)
    walk(m + 1, b)
  end
  local s = 0
  for v in
    wrap(function()
      walk(1, 6000)
    end)
  do
    s = s + v
  end
  return s
end
function M.errors()
  local s = 0
  for i = 1, 1500 do
    local c = create(function()
      yield(i)
      error(i, 0)
    end)
    assert(resume(c))
    local ok, e = resume(c)
    assert(not ok and e == i)
    s = s + e
  end
  return s
end
return M
