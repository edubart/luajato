-- train
local M = {}
local function output(x)
  return ("%.8f"):format(x)
end
function M.simpson()
  local n = 24000
  local s = 0
  for i = 0, n do
    local x = i / n
    local w = (i == 0 or i == n) and 1 or (i % 2 == 0 and 2 or 4)
    s = s + w * 4 / (1 + x * x)
  end
  local pi = s / (3 * n)
  assert(math.abs(pi - math.pi) < 1e-12)
  return output(pi)
end
function M.bisection()
  local s = 0
  for i = 1, 500 do
    local l, h = 0, 10
    for j = 1, 40 do
      local m = (l + h) / 2
      if m * m * m > i then
        h = m
      else
        l = m
      end
    end
    s = s + l
  end
  return output(s)
end
function M.newton()
  local s = 0
  for i = 1, 2000 do
    local x = 50
    for j = 1, 10 do
      x = 0.5 * (x + i / x)
    end
    s = s + x
  end
  return output(s)
end
function M.rk4()
  local function f(t, y)
    return math.sin(t) - y * 0.5
  end
  local y, h = 0, 0.001
  for i = 1, 10000 do
    local t = i * h
    local a = f(t, y)
    local b = f(t + h / 2, y + a * h / 2)
    local c = f(t + h / 2, y + b * h / 2)
    local d = f(t + h, y + c * h)
    y = y + h * (a + 2 * b + 2 * c + d) / 6
  end
  return output(y)
end
function M.horner_derivative()
  local a = {}
  for i = 1, 64 do
    a[i] = i % 7 - 3
  end
  local s = 0
  for i = 1, 1000 do
    local x, p, q = i / 1000, 0, 0
    for j = 64, 1, -1 do
      q = q * x + p
      p = p * x + a[j]
    end
    s = s + p + q
  end
  return output(s)
end
function M.tridiagonal()
  local x, y = {}, {}
  local n = 10000
  x[1] = 0.25
  y[1] = 1
  for i = 2, n do
    local d = 4 - x[i - 1]
    x[i] = 1 / d
    y[i] = (i % 9 - y[i - 1]) / d
  end
  for i = n - 1, 1, -1 do
    y[i] = y[i] - x[i] * y[i + 1]
  end
  return output(y[100] + y[500])
end
function M.cholesky()
  local a = {}
  for i = 1, 60 do
    local row = {}
    for j = 1, i do
      local s = (i == j and 60 or 0) + 1 / (i + j)
      for k = 1, j - 1 do
        s = s - row[k] * (i == j and row[k] or a[j][k])
      end
      row[j] = i == j and math.sqrt(s) or s / a[j][j]
    end
    a[i] = row
  end
  return output(a[60][60] + a[22][4])
end
function M.heat_equation()
  local a, b = {}, {}
  for i = 1, 256 do
    a[i] = i == 128 and 100 or 0
    b[i] = 0
  end
  for j = 1, 300 do
    for i = 2, 255 do
      b[i] = (a[i - 1] + 2 * a[i] + a[i + 1]) * 0.25
    end
    a, b = b, a
  end
  return output(a[128])
end
function M.bezier()
  local s = 0
  for i = 1, 20000 do
    local t = i / 20000
    local u = 1 - t
    s = s + u * u * u * 5 + 3 * u * u * t * 4 + 3 * u * t * t * 12 + t * t * t * 3
  end
  return output(s)
end
function M.logistic()
  local s = 0
  for i = 1, 4000 do
    local x = (i - 2000) / 500
    local y = i % 3 == 0 and 1 or 0
    local p = 1 / (1 + math.exp(-x))
    s = s - y * math.log(p) - (1 - y) * math.log(1 - p)
  end
  return output(s)
end
return M
