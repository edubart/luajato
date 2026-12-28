-- train
local M = {}

-- A STREAM-inspired sequence recast for Lua arrays. Small cache-resident
-- working set, with a single score for the entire four-kernel cycle.
function M.stream_cycle()
  local n = 10000
  local a, b, c = {}, {}, {}
  for i = 1, n do
    a[i] = i % 29
  end
  for _ = 1, 3 do
    for i = 1, n do
      c[i] = a[i]
    end
    for i = 1, n do
      b[i] = 3 * c[i]
    end
    for i = 1, n do
      c[i] = a[i] + b[i]
    end
    for i = 1, n do
      a[i] = b[i] + 3 * c[i]
    end
  end
  local s = 0
  for i = 1, n do
    assert(a[i] == (i % 29) * 3375)
    s = s + i * a[i]
  end
  return s
end

-- LINPACK-style dense solve. A rotated dominant diagonal requires pivoting.
function M.linpack_solve()
  local n = 50
  local a = {}
  for i = 1, n do
    local row, s = {}, 0
    for j = 1, n do
      local c = (i % n + 1 == j and 64 or 0) + ((i * j + j) % 79 - 39) / 64
      row[j] = c
      s = s + c * (j % 5 - 2)
    end
    row[n + 1] = s
    a[i] = row
  end
  local pivots = 0
  for k = 1, n - 1 do
    local pivot = k
    for i = k + 1, n do
      if math.abs(a[i][k]) > math.abs(a[pivot][k]) then
        pivot = i
      end
    end
    if pivot ~= k then
      a[k], a[pivot] = a[pivot], a[k]
      pivots = pivots + 1
    end
    local d = a[k]
    for i = k + 1, n do
      local row = a[i]
      local factor = row[k] / d[k]
      for j = k + 1, n + 1 do
        row[j] = row[j] - factor * d[j]
      end
    end
  end
  local x, s = {}, 0
  for i = n, 1, -1 do
    local v = a[i][n + 1]
    for j = i + 1, n do
      v = v - a[i][j] * x[j]
    end
    x[i] = v / a[i][i]
    assert(math.abs(x[i] - (i % 5 - 2)) < 1e-10)
    s = s + i * i * x[i]
  end
  assert(pivots == n - 1)
  return ("%.6f"):format(s)
end

-- Livermore-style hydro fragment and first-order recurrence.
local u, v = {}, {}
for i = 1, 15012 do
  u[i], v[i] = (i % 17) / 32, (i % 29) / 32
end
function M.hydro_fragment()
  local out = {}
  for i = 1, 15000 do
    out[i] = 0.5 + v[i] * (0.25 * u[i + 10] - 0.125 * u[i + 11])
  end
  local sum = 0
  for i, x in ipairs(out) do
    assert(x >= 0.4375 and x <= 0.625)
    sum = sum + x * i
  end
  return ("%.6f"):format(sum)
end

function M.first_recurrence()
  local out = {}
  local prev = 0
  for i = 1, 15000 do
    local curr = u[i] + v[i] * prev
    out[i] = curr
    prev = curr
  end
  local s = 0
  for i = 15000, 2, -1 do
    assert(math.abs(out[i] - v[i] * out[i - 1] - u[i]) < 1e-12)
    s = s + out[i]
  end
  return ("%.6f"):format(s)
end
return M
