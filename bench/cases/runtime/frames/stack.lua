-- train
-- Keep values live across stack growth, unwinds and adjustments of result counts.
local M = {}
local unpack = table.unpack or unpack

function M.unpack_overlap()
  local row = {}
  for i = 1, 96 do
    row[i] = i * i
  end
  local function probe(k, ...)
    return select("#", ...), select(k, ...)
  end
  local s = 0
  for i = 1, 3500 do
    local n = 8 + i % 88
    local k = i % n + 1
    local count, a, b = probe(k, unpack(row, 1, n))
    assert(count == n and a == k * k)
    if k == n then
      assert(b == nil)
    else
      assert(b == (k + 1) * (k + 1))
    end
    s = s + a + (b or 0)
  end
  return s
end

function M.open_capture()
  -- The bottom frame mutates locals belonging to every still-active frame.
  local mutators = {}
  local function dive(n, offset)
    if n == 0 then
      for i = 1, #mutators do
        mutators[i](i * 2)
      end
      return 0
    end
    local value = n + offset
    mutators[n] = function(delta)
      value = value + delta
      return value
    end
    return dive(n - 1, offset) + value
  end
  local s = 0
  for round = 1, 60 do
    local n = 96
    local t = dive(n, round)
    assert(t == n * round + 3 * n * (n + 1) / 2)
    assert(mutators[n](1) == round + n * 3 + 1)
    s = s + t
  end
  return s
end

function M.error_closure()
  local reader
  local function enter(key)
    local x = key
    reader = function()
      return x
    end
    x = 3 * x
    error(reader, 0)
  end
  local s = 0
  for i = 1, 1000 do
    local ok, reason = pcall(enter, i)
    assert(not ok and reason == reader and reason() == 3 * i)
    s = s + reason()
  end
  return s
end

function M.tail_fanout()
  -- Each tail call rotates the first three operands, preserving a trailing nil.
  local function rotate(count, a, b, c, ...)
    if count == 0 then
      return a, b, c, select("#", ...), ...
    end
    return rotate(count - 1, b, c, a, ...)
  end
  local s = 0
  for i = 1, 800 do
    local count = i % 67
    local a, b, c, n, p, q = rotate(count, 1, 2, 3, i, nil)
    assert(
      n == 2 and p == i and q == nil and a == count % 3 + 1 and b == a % 3 + 1 and c == b % 3 + 1
    )
    s = s + i * a
  end
  return s
end

function M.reentrant_handler()
  local errors = 0
  local function unexpected(v)
    error({ code = v }, 0)
  end
  local function handle(e)
    local ok, inner = pcall(unexpected, e.code + 1)
    assert(not ok and inner.code == e.code + 1)
    errors = errors + 1
    return e.code + inner.code
  end
  local sum = 0
  for i = 1, 800 do
    local ok, v = xpcall(function()
      unexpected(i)
    end, handle)
    assert(not ok and v == 2 * i + 1)
    sum = sum + v
  end
  assert(errors == 800)
  return sum
end

function M.vararg_constructor()
  local function pack(n, ...)
    local a = { n + 1, n + 2, ... }
    return select("#", ...), a
  end
  local function forward(n)
    if n % 2 == 0 then
      return n, nil, n * 3, nil
    end
    return nil, n * 2, n * 3
  end
  local total = 0
  for i = 1, 6000 do
    local n, a = pack(i, forward(i))
    assert(n == 3 + (1 - i % 2) and a[5] == 3 * i and a[6] == nil)
    if i % 2 == 0 then
      assert(a[3] == i and a[4] == nil)
    else
      assert(a[3] == nil and a[4] == 2 * i)
    end
    total = total + a[1] + a[2] + (a[3] or a[4]) + a[5]
  end
  return total
end

function M.suspended_recursion()
  local function descend(d)
    if d == 0 then
      local x, y = coroutine.yield(true)
      return x - y
    end
    local saved = d * 3
    return descend(d - 1) + saved
  end
  local total = 0
  for i = 1, 300 do
    local depth = 16 + i % 32
    local c = coroutine.create(descend)
    local ok, ready = coroutine.resume(c, depth)
    assert(ok and ready == true)
    local resumed, v = coroutine.resume(c, i, 2)
    assert(resumed and v == i - 2 + depth * (depth + 1) * 3 / 2)
    total = total + v
  end
  return total
end

function M.callback_unwind()
  local seen = 0
  local marker = {}
  local function fail(value)
    seen = seen + 1
    if value == "!" then
      error(marker, 0)
    end
    return value
  end
  for i = 1, 800 do
    local ok, err = pcall(string.gsub, "abcde!fghi", ".", fail)
    assert(not ok and err == marker)
  end
  assert(seen == 4800)
  return seen
end

function M.register_pressure()
  -- A call result feeds sixteen simultaneously live recurrences.
  local function seed(v)
    return v,
      v + 1,
      v + 2,
      v + 3,
      v + 4,
      v + 5,
      v + 6,
      v + 7,
      v + 8,
      v + 9,
      v + 10,
      v + 11,
      v + 12,
      v + 13,
      v + 14,
      v + 15
  end
  local function cycle(x)
    local a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p = seed(x)
    for t = 1, 31 do
      a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p =
        b + t,
        c + t,
        d + t,
        e + t,
        f + t,
        g + t,
        h + t,
        i + t,
        j + t,
        k + t,
        l + t,
        m + t,
        n + t,
        o + t,
        p + t,
        a + t
    end
    return a + b + c + d + e + f + g + h + i + j + k + l + m + n + o + p, a, p
  end
  local sum = 0
  for v = 1, 900 do
    local total, first, last = cycle(v)
    assert(total == 16 * (v + 496) + 120 and first == v + 511 and last == v + 510)
    sum = sum + total
  end
  return sum
end
return M
