-- train 55
-- Resource lifetimes and the interaction between scope exits and control flow.
local M = {}

function M.goto_cleanup()
  local live, released = 0, 0
  local mt = {
    __close = function(r, why)
      assert(why == nil and live == r.id)
      live = 0
      released = released + r.id
    end,
  }
  local s = 0
  for i = 1, 3200 do
    do
      local guard <close> = setmetatable({ id = i }, mt)
      live = i
      if i % 3 == 0 then
        goto next_item
      end
      s = s + i
    end
    ::next_item::
    assert(live == 0)
  end
  assert(released == 3200 * 3201 // 2)
  return s
end

function M.replaced_exception()
  local count = 0
  local mt = {
    __close = function(obj, reason)
      assert(reason == obj.message + 1)
      count = count + 1
      error(obj.message, 0)
    end,
  }
  local function run(i)
    local a <close> = setmetatable({ message = i }, mt)
    local b <close> = setmetatable({ message = i + 1 }, mt)
    error(i + 2, 0)
  end
  local total = 0
  for i = 1, 600 do
    local ok, err = pcall(run, i)
    assert(not ok and err == i)
    total = total + err
  end
  assert(count == 1200)
  return total
end

function M.optional_guard()
  local closed = 0
  local mt = {
    __close = function()
      closed = closed + 1
    end,
  }
  local function open(i)
    if i % 3 == 1 then
      return nil
    end
    if i % 3 == 2 then
      return false
    end
    return setmetatable({ value = i }, mt)
  end
  local total = 0
  for i = 1, 9000 do
    local file <close> = open(i)
    if file then
      total = total + file.value
    end
  end
  assert(closed == 3000)
  return total
end

function M.return_snapshot()
  local mt = {
    __close = function(t)
      t.cell.value = t.cell.value * 3
    end,
  }
  local function run(cell)
    local guard <close> = setmetatable({ cell = cell }, mt)
    return cell.value, nil, cell
  end
  local sum = 0
  for i = 1, 2500 do
    local x, y, r = run({ value = i })
    assert(x == i and y == nil and r.value == 3 * x)
    sum = sum + x * r.value
  end
  return sum
end

function M.iterator_failure()
  local released = 0
  local mt = {
    __close = function(t, why)
      assert(why == t.code)
      released = released + 1
    end,
  }
  local function step(state, control)
    if control == state.stop then
      error(state.code, 0)
    end
    return control + 1
  end
  local function run(i)
    local item = setmetatable({ stop = i % 37, code = i }, mt)
    for _ in step, item, 0, item do
    end
  end
  local sum = 0
  for i = 1, 800 do
    local ok, err = pcall(run, i)
    assert(not ok and err == i and released == i)
    sum = sum + err
  end
  return sum
end

function M.close_yield()
  local mt = {
    __close = function(v)
      local reply = coroutine.yield(v.index)
      assert(reply == v.index * 2)
    end,
  }
  local function producer()
    for i = 1, 2000 do
      local guard <close> = setmetatable({ index = i }, mt)
    end
    return 0
  end
  local nextvalue = coroutine.wrap(producer)
  local s, x = 0, nextvalue()
  for i = 1, 2000 do
    assert(x == i)
    s = s + x
    x = nextvalue(i * 2)
  end
  assert(x == 0)
  return s
end

function M.cancellation_error()
  local mt = {
    __close = function(v, why)
      assert(why == nil)
      error(v, 0)
    end,
  }
  local function worker(token)
    local resource <close> = token
    coroutine.yield(1)
  end
  local s = 0
  for i = 1, 600 do
    local c = coroutine.create(worker)
    local token = setmetatable({ id = i }, mt)
    local started, step = coroutine.resume(c, token)
    assert(started and step == 1)
    local ok, err = coroutine.close(c)
    assert(not ok and err == token and coroutine.status(c) == "dead")
    s = s + err.id
  end
  return s
end

function M.nested_rollback()
  local active, closed = 0, 0
  local mt = {
    __close = function(v, why)
      assert(active == v.depth and why == v.reason)
      active = active - 1
      closed = closed + 1
    end,
  }
  local function descend(n, reason)
    if n == 0 then
      if reason then
        error(reason, 0)
      end
      return 1
    end
    active = active + 1
    local guard <close> = setmetatable({ depth = active, reason = reason }, mt)
    return descend(n - 1, reason) + 1
  end
  local sum = 0
  for i = 1, 384 do
    local reason = i % 2 == 0 and i or nil
    local ok, value = pcall(descend, 16, reason)
    assert(active == 0 and closed == 16 * i)
    if reason then
      assert(not ok and value == reason)
    else
      assert(ok and value == 17)
    end
    sum = sum + value
  end
  return sum
end

function M.close_captured_local()
  local mt = {
    __close = function(t)
      t.update(t.delta)
    end,
  }
  local function run(i)
    local value = i
    local function read()
      return value
    end
    local function update(x)
      value = value + x
    end
    local guard <close> = setmetatable({ update = update, delta = 2 * i }, mt)
    return read
  end
  local total = 0
  for i = 1, 3000 do
    local f = run(i)
    local v = f()
    assert(v == 3 * i)
    total = total + v
  end
  return total
end

function M.close_vararg()
  local mt = {
    __close = function(t)
      t.args[1] = 0
      t.args.n = 1
    end,
  }
  local function snapshot(...args)
    local guard <close> = setmetatable({ args = args }, mt)
    return args, ...
  end
  local total = 0
  for i = 1, 2500 do
    local args, a, b, c = snapshot(i, nil, 2 * i)
    assert(args[1] == 0 and args.n == 1)
    assert(a == i and b == nil and c == 2 * i)
    total = total + a + c
  end
  return total
end
return M
