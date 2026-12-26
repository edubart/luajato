-- train 55 loop
-- a heat step on a grid of rows, three rows at a time
local N = 60
local function grid(v) local g = {} for i = 1, N do g[i] = {} for j = 1, N do g[i][j] = v * (i + j) end end return g end
local g, h = grid(0.5), grid(0.0)
local function step(g, h, reps)
  for r = 1, reps do
    for i = 2, N - 1 do
      for j = 2, N - 1 do
        h[i][j] = g[i][j] + 0.1 * (g[i - 1][j] + g[i + 1][j] + g[i][j - 1] + g[i][j + 1] - 4 * g[i][j])
      end
    end
    g, h = h, g
  end
  return g[N // 2][N // 3]
end
print(string.format("%.6f", step(g, h, 75)))
