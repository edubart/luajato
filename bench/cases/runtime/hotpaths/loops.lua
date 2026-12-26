-- train
-- Short inner loops run many times before the enclosing function is hot.
-- Keep the call count high enough to exercise both compilation decisions.
local M = {}
local n = 2048
local function triangular(k)
  return k * (k + 1) / 2
end

-- Alternate two buffers so the next pass reads the previous pass's stores.
function M.row_copy()
  local src, dst = {}, {}
  for j = 1, 47 do
    src[j] = 3 * j
  end
  local function copy(row, into, delta)
    for i = 1, #row do
      into[i] = row[i] + delta
    end
  end
  local s = 0
  for i = 1, n do
    copy(src, dst, i)
    src, dst = dst, src
    s = s + src[i % 47 + 1]
  end
  for j = 1, 47 do
    assert(src[j] == 3 * j + triangular(n))
  end
  return s
end

-- The comparator has one prototype and a fresh upvalue on each call.
function M.captured_comparator()
  local a = {}
  for i = 1, 53 do
    a[i] = i * 29 % 53
  end
  local function find(values, before)
    local x = values[1]
    for j = 2, #values do
      if before(values[j], x) then
        x = values[j]
      end
    end
    return x
  end
  local s = 0
  for i = 1, n do
    local descending = i % 4 == 0
    local x = find(a, function(x, y)
      if descending then
        return x > y
      end
      return x < y
    end)
    assert(x == (descending and 52 or 0))
    s = s + i * x
  end
  return s
end

-- Keep a carried value and an induction variable live across a cold back edge.
function M.repeated_restart()
  local function scan(stop)
    local i, s, retries = 1, 0, 0
    while i <= 48 do
      if i == stop and retries == 0 then
        retries = 1
        i = 1
      else
        s = s + i
        i = i + 1
      end
    end
    return s
  end
  local s = 0
  for i = 1, n do
    local p = i % 48 + 1
    local value = scan(p)
    assert(value == 1176 + triangular(p - 1))
    s = s + value
  end
  return s
end

-- Changing direction, trip count and step at one numeric-for instruction.
function M.bidirectional_stride()
  local function fold(first, last, step)
    local v = 0
    for i = first, last, step do
      v = v + i
    end
    return v
  end
  local s = 0
  for i = 1, n do
    local h = i % 5 + 1
    local count = i % 67
    local last = i + h * (count - 1)
    local v
    if i % 3 == 0 then
      v = fold(last, i, -h)
    else
      v = fold(i, last, h)
    end
    assert(v == count * (i + last) / 2)
    s = s + v
  end
  return s
end

-- A Lua callback is reached from gsub. Captures are variable width.
function M.pattern_callback()
  local function transform(x)
    return tostring(10000 - tonumber(x))
  end
  local s = 0
  for i = 1, 1536 do
    local line, k = string.gsub("r" .. i .. "=" .. (i + 100) .. ";" .. i, "(%d+)", transform)
    assert(k == 3 and line == "r" .. (10000 - i) .. "=" .. (9900 - i) .. ";" .. (10000 - i))
    s = s + line:byte(5) + line:byte(-1)
  end
  return s
end

-- Alternate predictable and high-entropy branches in long blocks.
function M.branch_phases()
  local inputs = {}
  local x = 17
  for i = 1, 128 do
    x = (x * 25173 + 13849) % 65536
    inputs[i] = x
  end
  local function partition(limit)
    local low, high = 0, 0
    for i = 1, #inputs do
      local v = inputs[i]
      if v < limit then
        low = low + v
      else
        high = high + v
      end
    end
    return low, high
  end
  local limits = { 0, 32768, 65536, 8192 }
  local total, s = 0, 0
  for _, v in ipairs(inputs) do
    total = total + v
  end
  for i = 1, n do
    local a, b = partition(limits[math.floor((i - 1) / 512) + 1])
    assert(a + b == total)
    s = s + a * i + b
  end
  return s
end

-- Two exits from nested scans return a different number of results.
function M.nested_search()
  local grid = {}
  for i = 1, 8 do
    grid[i] = {}
    for j = 1, 8 do
      grid[i][j] = (i - 1) * 8 + j
    end
  end
  local function locate(x)
    for i = 1, 8 do
      for j = 1, 8 do
        if grid[i][j] == x then
          return i, j
        end
      end
    end
    return false
  end
  local s = 0
  for i = 1, n do
    local x = i * 19 % 67
    local row, col = locate(x)
    if x > 0 and x <= 64 then
      assert((row - 1) * 8 + col == x)
      s = s + row * col
    else
      assert(row == false and col == nil)
    end
  end
  return s
end

-- A positive bound can shrink during a loop driven by an explicit condition.
function M.shrinking_bound()
  local function consume(q)
    local i, total = 1, 0
    while i <= q.last do
      total = total + q[i] + q[q.last]
      q.last = q.last - 1
      i = i + 1
    end
    return total
  end
  local a, s = {}, 0
  for i = 1, 120 do
    a[i] = i
  end
  for i = 1, n do
    local m = i % 61
    a.last = 2 * m
    local t = consume(a)
    assert(t == m * (2 * m + 1) and a.last == m)
    s = s + t
  end
  return s
end

-- Keep multiple carried accumulators live through returns and back edges.
function M.prefix_moments()
  local function scan(m)
    local a, b, c, d, e = 0, 0, 0, 0, 0
    for i = 1, m do
      a = a + 1
      b = b + a
      c = c + b
      d = d + c
      e = e + d
    end
    return a, b, c, d, e
  end
  local s = 0
  for i = 1, n do
    local m = i % 79
    local a, b, c, d, e = scan(m)
    assert(a == m and b == triangular(m) and c * 3 == b * (m + 2))
    assert(d * 4 == c * (m + 3) and e * 5 == d * (m + 4))
    s = s + e
  end
  return s
end
return M
