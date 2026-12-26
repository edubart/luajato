-- train
-- PolyBench-inspired dense kernels. Inputs are dyadic so reductions can be
-- checked against identities independently of contraction and reassociation.
local M = {}
local function vector(n, seed)
  local a = {}
  for i = 1, n do
    a[i] = seed and ((i * seed + i * i) % 67 - 33) / 64 or 0
  end
  return a
end
local function matrix(m, n, seed)
  local a = {}
  for i = 1, m do
    a[i] = vector(n, seed and seed + i)
  end
  return a
end
local function dot(a, b)
  local s = 0
  for i = 1, #a do
    s = s + a[i] * b[i]
  end
  return s
end
local function digest(a)
  local s = 0
  for i, row in ipairs(a) do
    for j, x in ipairs(row) do
      s = s + x * ((i * 17 + j) % 101 + 1)
    end
  end
  return ("%.5f"):format(s)
end
local m, n = 141, 157
local a, b, x, y = matrix(m, n, 3), matrix(m, n, 13), vector(n, 7), vector(m, 17)

function M.atax()
  local tmp, z = vector(m), vector(n)
  for i = 1, m do
    local row = a[i]
    local v = dot(row, x)
    tmp[i] = v
    for j = 1, n do
      z[j] = z[j] + v * row[j]
    end
  end
  assert(dot(x, z) == dot(tmp, tmp))
  return digest({ tmp, z })
end

function M.bicg()
  local q, s = vector(m), vector(n)
  for i = 1, m do
    local v = 0
    for j = 1, n do
      local c = a[i][j]
      s[j] = s[j] + y[i] * c
      v = v + c * x[j]
    end
    q[i] = v
  end
  assert(dot(q, y) == dot(s, x))
  return digest({ q, s })
end

function M.gesummv()
  local out = {}
  for i = 1, m do
    local s, t = 0, 0
    for j = 1, n do
      s = s + a[i][j] * x[j]
      t = t + b[i][j] * x[j]
    end
    out[i] = 2 * s - 3 * t
  end
  for i = 1, m, 8 do
    assert(out[i] == 2 * dot(a[i], x) - 3 * dot(b[i], x))
  end
  return digest({ out })
end

function M.gemver()
  local u, v = vector(m, 5), vector(n, 11)
  local c, w, z = matrix(m, n), vector(m), vector(n)
  for i = 1, m do
    for j = 1, n do
      c[i][j] = a[i][j] + u[i] * v[j] + y[i] * x[j]
    end
  end
  for j = 1, n do
    local s = v[j]
    for i = 1, m do
      s = s + 2 * c[i][j] * y[i]
    end
    z[j] = s
  end
  for i = 1, m do
    w[i] = 3 * dot(c[i], z)
  end
  assert(2 * dot(y, w) == 3 * (dot(z, z) - dot(v, z)))
  return digest({ w, z })
end

function M.syr2k()
  local d = matrix(31, 31)
  for i = 1, 31 do
    for j = 1, i do
      local s = 0
      for k = 1, 41 do
        s = s + a[i][k] * b[j][k] + b[i][k] * a[j][k]
      end
      d[i][j] = s
    end
  end
  for i = 1, 31 do
    local s = 0
    for k = 1, 41 do
      s = s + a[i][k] * b[i][k]
    end
    assert(d[i][i] == 2 * s)
  end
  return digest(d)
end

function M.trmm()
  -- Multiply from the left by a transposed lower unit triangular matrix.
  local d = matrix(35, 32, 13)
  for i = 1, 35 do
    for k = i + 1, 35 do
      for j = 1, 32 do
        d[i][j] = d[i][j] + a[k][i] * d[k][j]
      end
    end
  end
  for i = 1, 35 do
    local s = b[i][9]
    for k = i + 1, 35 do
      s = s + a[k][i] * b[k][9]
    end
    assert(d[i][9] == s)
  end
  return digest(d)
end

function M.doitgen()
  local tensor = {}
  for i = 1, 10 do
    tensor[i] = matrix(9, 16, 7 + i)
  end
  local tmp = vector(16)
  for i = 1, 10 do
    for j = 1, 9 do
      local line = tensor[i][j]
      for p = 1, 16 do
        local s = 0
        for k = 1, 16 do
          s = s + line[k] * a[k][p]
        end
        tmp[p] = s
      end
      for p = 1, 16 do
        line[p] = tmp[p]
      end
    end
  end
  local values = {}
  for i, slab in ipairs(tensor) do
    local row = vector(16, 7 + i + 9)
    local s = 0
    for k = 1, 16 do
      s = s + row[k] * a[k][3]
    end
    assert(slab[9][3] == s)
    values[i] = digest(slab)
  end
  return table.concat(values, ",")
end

function M.correlation()
  local cols = matrix(20, m)
  local result = matrix(20, 20)
  for j = 1, 20 do
    local s = 0
    for i = 1, m do
      s = s + a[i][j]
    end
    local mean = s / m
    for i = 1, m do
      cols[j][i] = a[i][j] - mean
    end
    local norm = math.sqrt(dot(cols[j], cols[j]))
    for i = 1, m do
      cols[j][i] = cols[j][i] / norm
    end
  end
  for j = 1, 20 do
    for k = 1, j do
      local r = dot(cols[j], cols[k])
      assert(math.abs(r) <= 1.0000001)
      result[j][k], result[k][j] = r, r
    end
    assert(math.abs(result[j][j] - 1) < 1e-10)
  end
  return digest(result)
end

function M.gram_schmidt()
  local cols = matrix(18, 80, 27)
  for j = 1, 18 do
    for i = 1, j - 1 do
      local c = dot(cols[i], cols[j])
      for k = 1, 80 do
        cols[j][k] = cols[j][k] - c * cols[i][k]
      end
    end
    local len = math.sqrt(dot(cols[j], cols[j]))
    for k = 1, 80 do
      cols[j][k] = cols[j][k] / len
    end
    assert(
      math.abs(dot(cols[j], cols[j]) - 1) < 1e-10
        and (j == 1 or math.abs(dot(cols[1], cols[j])) < 1e-10)
    )
  end
  return digest(cols)
end

function M.durbin()
  -- Solve a symmetric Toeplitz system by Levinson-Durbin recursion.
  local r, z = vector(190), {}
  for k = 1, #r do
    r[k] = 0.2 * math.cos(k) / (k + 1)
  end
  local err = 1
  for k = 1, #r do
    local s = r[k]
    for j = 1, k - 1 do
      s = s + r[k - j] * z[j]
    end
    local h = -s / err
    local t = {}
    for j = 1, k - 1 do
      t[j] = z[j] + h * z[k - j]
    end
    t[k], z = h, t
    err = err * (1 - h * h)
  end
  for k = 1, #r, 7 do
    local residual = r[k]
    for j = 1, #r do
      residual = residual + z[j] * (r[math.abs(j - k)] or 1)
    end
    assert(math.abs(residual) < 1e-10)
  end
  return digest({ z })
end

function M.seidel_2d()
  local d = matrix(42, 42, 9)
  for t = 1, 7 do
    for i = 2, 41 do
      local top, mid, bot = d[i - 1], d[i], d[i + 1]
      for j = 2, 41 do
        mid[j] = (
          top[j - 1]
          + top[j]
          + top[j + 1]
          + mid[j - 1]
          + mid[j]
          + mid[j + 1]
          + bot[j - 1]
          + bot[j]
          + bot[j + 1]
        ) / 9
      end
    end
  end
  for i = 2, 41 do
    for j = 2, 41 do
      assert(math.abs(d[i][j]) < 0.52)
    end
  end
  return digest(d)
end

function M.fdtd_2d()
  local size = 33
  local ex, ey, h = matrix(size, size), matrix(size, size), matrix(size, size)
  for t = 1, 14 do
    for j = 1, size do
      ey[1][j] = t / 16
    end
    for i = 2, size do
      for j = 1, size do
        ey[i][j] = ey[i][j] - 0.5 * (h[i][j] - h[i - 1][j])
      end
    end
    for i = 1, size do
      for j = 2, size do
        ex[i][j] = ex[i][j] - 0.5 * (h[i][j] - h[i][j - 1])
      end
    end
    for i = 1, size - 1 do
      for j = 1, size - 1 do
        h[i][j] = h[i][j] - 0.7 * (ex[i][j + 1] - ex[i][j] + ey[i + 1][j] - ey[i][j])
      end
    end
  end
  assert(h[14][14] > 0 and h[15][14] == 0 and h[1][1] ~= h[1][32])
  return digest(h)
end

function M.trisolv()
  local rhs, z = vector(m), vector(m)
  for i = 1, m do
    local s = 4 * y[i]
    for j = 1, i - 1 do
      s = s + a[i][j] * y[j]
    end
    rhs[i] = s
  end
  for i = 1, m do
    local s = rhs[i]
    for j = 1, i - 1 do
      s = s - a[i][j] * z[j]
    end
    z[i] = s / 4
    assert(z[i] == y[i])
  end
  return digest({ rhs, z })
end

return M
