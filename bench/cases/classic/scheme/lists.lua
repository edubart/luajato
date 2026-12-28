-- holdout
-- train: takl
-- Scheme and Gabriel-style workloads using pair objects, closures and sharing.
local M = {}
local function list(n)
  local tail = nil
  for i = 1, n do
    tail = { i, tail }
  end
  return tail
end

function M.takl()
  local function shorter(a, b)
    while a and b do
      a, b = a[2], b[2]
    end
    return b ~= nil
  end
  local function take(x, y, z)
    if not shorter(y, x) then
      return z
    end
    return take(take(x[2], y, z), take(y[2], z, x), take(z[2], x, y))
  end
  local result = take(list(14), list(9), list(5))
  local n = result[1]
  for i = n, 1, -1 do
    assert(result[1] == i)
    result = result[2]
  end
  assert(not result)
  return n
end

function M.cpstak()
  local function run(x, y, z, k)
    if x <= y then
      return k(z)
    end
    return run(x - 1, y, z, function(a)
      return run(y - 1, z, x, function(b)
        return run(z - 1, x, y, function(c)
          return run(a, b, c, k)
        end)
      end)
    end)
  end
  return run(14, 9, 5, function(v)
    return v
  end)
end

function M.divrec()
  local function halve(l)
    if not l then
      return nil
    end
    return { l[1], halve(l[2][2]) }
  end
  local s = 0
  for n = 2, 256, 2 do
    local result = halve(list(n))
    for i = n, 2, -2 do
      assert(result[1] == i)
      s = s + result[1]
      result = result[2]
    end
    assert(result == nil)
  end
  return s
end

function M.destructive_splice()
  local buckets = {}
  for i = 1, 30 do
    buckets[i] = list(100)
  end
  for i = 1, 500 do
    local src, dst = i % 30 + 1, (i + 7) % 30 + 1
    local head = buckets[src]
    for j = 1, 25 do
      local rest = head[2]
      head[2], buckets[dst] = buckets[dst], head
      head = rest
    end
    buckets[src] = head
  end
  local count, sum, s = 0, 0, 0
  for i, head in ipairs(buckets) do
    local p = head
    while p do
      count = count + 1
      sum = sum + p[1]
      s = s + count * p[1]
      p = p[2]
    end
  end
  assert(sum == 30 * 5050 and count == 3000)
  return s
end

function M.mperm()
  -- Materialize all insertion permutations. Unchanged tails are shared.
  local function insert_all(l, v, out)
    out[#out + 1] = { v, l }
    if not l then
      return
    end
    local start = #out + 1
    insert_all(l[2], v, out)
    for i = start, #out do
      out[i] = { l[1], out[i] }
    end
  end
  local perms = { { 1 } }
  for i = 2, 7 do
    local next_set = {}
    for _, l in ipairs(perms) do
      insert_all(l, i, next_set)
    end
    perms = next_set
  end
  assert(#perms == 5040)
  local sum = 0
  for i, row in ipairs(perms) do
    local value, p = 0, row
    while p do
      value = value * 10 + p[1]
      p = p[2]
    end
    sum = sum + value
  end
  assert(sum == 4444444 * 5040)
  return sum
end

function M.lazy_triples()
  local function stream(c, b, a)
    while true do
      a = a + 1
      if a > b then
        b, a = b + 1, 1
      end
      if b >= c then
        c, b, a = c + 1, 1, 1
      end
      if a * a + b * b == c * c then
        return {
          a,
          b,
          c,
          function()
            return stream(c, b, a)
          end,
        }
      end
    end
  end
  local p, sum = stream(2, 1, 0), 0
  for i = 1, 45 do
    assert(p[1] ^ 2 + p[2] ^ 2 == p[3] ^ 2)
    sum = sum + i * p[3]
    p = p[4]()
  end
  return sum
end

function M.equal_cycles()
  local function equal(x, y, seen)
    if x == y then
      return true
    end
    if type(x) ~= "table" or type(y) ~= "table" then
      return false
    end
    if seen[x] then
      return seen[x] == y
    end
    seen[x] = y
    return equal(x[1], y[1], seen) and equal(x[2], y[2], seen)
  end
  local function ring(n)
    local first = list(n)
    local tail = first
    while tail[2] do
      tail = tail[2]
    end
    tail[2] = first
    return first, tail
  end
  local a = ring(400)
  local b, tail = ring(400)
  local count = 0
  for i = 1, 28 do
    tail[1] = i % 2
    local match = equal(a, b, {})
    assert(match == (i % 2 == 1))
    if match then
      count = count + i
    end
  end
  return count
end

function M.triangl()
  -- Triangular peg solitaire. A move toggles the two pegs and landing hole.
  local index, board, moves = {}, {}, {}
  for r = 1, 5 do
    index[r] = {}
    for j = 1, r do
      board[#board + 1] = r > 1
      index[r][j] = #board
    end
  end
  for r = 1, 5 do
    for j = 1, r do
      for _, d in ipairs({ { 0, 1 }, { 1, 0 }, { 1, 1 } }) do
        local dr, dc = d[1], d[2]
        if index[r + 2 * dr] and index[r + 2 * dr][j + 2 * dc] then
          local a, b, c = index[r][j], index[r + dr][j + dc], index[r + 2 * dr][j + 2 * dc]
          moves[#moves + 1] = { a, b, c }
          moves[#moves + 1] = { c, b, a }
        end
      end
    end
  end
  assert(#moves == 36)
  local function solve(left)
    if left == 1 then
      return board[1]
    end
    for _, m in ipairs(moves) do
      local a, b, c = m[1], m[2], m[3]
      if board[a] and board[b] and not board[c] then
        board[a], board[b], board[c] = false, false, true
        if solve(left - 1) then
          return true
        end
        board[a], board[b], board[c] = true, true, false
      end
    end
    return false
  end
  assert(solve(14))
  for i = 2, 15 do
    assert(not board[i])
  end
  return "apex"
end
return M
