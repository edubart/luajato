-- evaluation
-- Serial analogues of the NAS kernels, with small independent input sets.
local M = {}
local function random()
  local seed = 13
  return function()
    seed = seed * 16807 % 2147483647
    return seed / 2147483647
  end
end

function M.gaussian_pairs()
  local bins = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  local rng, n, s1, s2 = random(), 0, 0, 0
  for i = 1, 8000 do
    local x, y = rng() * 2 - 1, rng() * 2 - 1
    local r = x * x + y * y
    if r > 0 and r < 1 then
      local scale = math.sqrt(-2 * math.log(r) / r)
      x, y = scale * x, scale * y
      s1, s2 = s1 + x, s2 + y
      local k = math.floor(math.max(math.abs(x), math.abs(y))) + 1
      bins[k] = bins[k] + 1
      n = n + 1
    end
  end
  assert(n > 5800 and n < 6800 and math.abs(s1) + math.abs(s2) < 500)
  return table.concat(bins, ",") .. (" %.6f %.6f"):format(s1, s2)
end

function M.integer_rank()
  local rng = random()
  local keys, count, sorted = {}, {}, {}
  for k = 0, 1023 do
    count[k] = 0
  end
  for i = 1, 6000 do
    local k = math.floor((rng() + rng() + rng() + rng()) * 256)
    keys[i] = k
    count[k] = count[k] + 1
  end
  for i = 1, 1023 do
    count[i] = count[i] + count[i - 1]
  end
  for i = 1, #keys do
    local k = keys[i]
    sorted[count[k]] = k
    count[k] = count[k] - 1
  end
  local sum = 0
  for i, k in ipairs(sorted) do
    assert(k >= (sorted[i - 1] or 0) and i > count[k])
    sum = sum + i * k
  end
  assert(#keys == #sorted)
  return sum
end

function M.conjugate_gradient()
  -- Five-band positive definite system in compressed sparse row storage.
  local val, col, start, x, r, p, q = {}, {}, {}, {}, {}, {}, {}
  local n = 320
  for i = 1, n do
    start[i] = #val + 1
    x[i], r[i] = 0, 0
    for _, j in ipairs({ i - 13, i - 1, i, i + 1, i + 13 }) do
      if j >= 1 and j <= n then
        local v = j == i and (7 + i % 3) or -1
        val[#val + 1], col[#col + 1] = v, j
        r[i] = r[i] + v * (j % 11 - 5)
      end
    end
    p[i] = r[i]
  end
  start[n + 1] = #val + 1
  local rr = 0
  for i = 1, n do
    rr = rr + r[i] * r[i]
  end
  for k = 1, 21 do
    local pq = 0
    for i = 1, n do
      local s = 0
      for j = start[i], start[i + 1] - 1 do
        s = s + val[j] * p[col[j]]
      end
      q[i], pq = s, pq + p[i] * s
    end
    local alpha, next_rr = rr / pq, 0
    for i = 1, n do
      x[i], r[i] = x[i] + alpha * p[i], r[i] - alpha * q[i]
      next_rr = next_rr + r[i] * r[i]
    end
    local beta = next_rr / rr
    for i = 1, n do
      p[i] = r[i] + beta * p[i]
    end
    rr = next_rr
  end
  local sum = 0
  for i = 1, n do
    assert(math.abs(x[i] - (i % 11 - 5)) < 1e-7)
    sum = sum + x[i] * i
  end
  return ("%.3f"):format(sum)
end

-- Two-grid correction recursively applied to a 1D Dirichlet problem.
local function blank(n)
  local a = {}
  for i = 0, n do
    a[i] = 0
  end
  return a
end
local function cycle(u, f, n)
  if n == 2 then
    u[1] = f[1] / 2
    return
  end
  local function smooth()
    for color = 1, 2 do
      for j = color, n - 1, 2 do
        u[j] = (u[j - 1] + u[j + 1] + f[j]) / 2
      end
    end
  end
  smooth()
  local residual = blank(n)
  for j = 1, n - 1 do
    residual[j] = f[j] + u[j - 1] + u[j + 1] - 2 * u[j]
  end
  local coarse, d = blank(n / 2), blank(n / 2)
  for j = 1, n / 2 - 1 do
    coarse[j] = residual[j * 2 - 1] + 2 * residual[j * 2] + residual[j * 2 + 1]
  end
  cycle(d, coarse, n / 2)
  for j = 1, n / 2 do
    u[j * 2] = u[j * 2] + d[j]
    u[j * 2 - 1] = u[j * 2 - 1] + (d[j] + d[j - 1]) / 2
  end
  smooth()
end
function M.multigrid()
  local n = 2048
  local u, f = blank(n), blank(n)
  for i = 1, n - 1 do
    f[i] = 2
  end
  cycle(u, f, n)
  local s = 0
  for i = 1, n - 1 do
    assert(u[i] == i * (n - i))
    s = s + i * u[i]
  end
  return ("%.0f"):format(s)
end
return M
