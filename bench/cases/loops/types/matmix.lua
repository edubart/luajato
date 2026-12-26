-- train loop
-- matrix kernels on rows: some rows are integers, some floats (coefficients
-- that happen to be whole), in several nested loops
local function mat(n, f) local m = {} for i = 1, n do local r = {} m[i] = r for j = 1, n do r[j] = f(i, j) end end return m end
local n = 40
local A = mat(n, function (i, j) return i == j and 4 or (i + j) % 3 == 0 and 0.5 or 0 end)
local L = mat(n, function (i, j) return i == j and 1 or 0 end)
local function lu(A, L, U, n)
  for i = 1, n do for j = 1, n do U[i][j] = A[i][j] end end
  for k = 1, n do
    local Uk = U[k]
    for i = k + 1, n do
      local Ui, Li = U[i], L[i]
      local f = Ui[k] / Uk[k]
      Li[k] = f
      for j = k, n do Ui[j] = Ui[j] - f * Uk[j] end
    end
  end
end
local function solve(L, U, b, x, y, n)
  for i = 1, n do
    local s, Li = b[i], L[i]
    for j = 1, i - 1 do s = s - Li[j] * y[j] end
    y[i] = s
  end
  for i = n, 1, -1 do
    local s, Ui = y[i], U[i]
    for j = i + 1, n do s = s - Ui[j] * x[j] end
    x[i] = s / Ui[i]
  end
  local r = 0
  for i = 1, n do r = r + x[i] * b[i] end
  return r
end
local U = mat(n, function () return 0 end)
local b, x, y = {}, {}, {}
for i = 1, n do b[i], x[i], y[i] = i, 0, 0 end
local t = 0
for r = 1, 60 do lu(A, L, U, n) for q = 1, 8 do b[q] = (r + q) % 5 t = t + solve(L, U, b, x, y, n) end end
print(string.format("%.6f", t))
