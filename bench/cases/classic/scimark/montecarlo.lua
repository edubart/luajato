-- train
local M = {}
-- SciMark's 17-word lagged Fibonacci generator. Count hits in the unit disk.
function M.montecarlo()
  local m, j, seed = {}, 1, 101009
  for i = 17, 1, -1 do
    seed = (seed * 9069) % 2147483648
    m[i] = seed
  end
  local function rand()
    local h = j - 5
    if h < 1 then
      h = h + 17
    end
    local k = m[h] - m[j]
    if k < 0 then
      k = k + 2147483647
    end
    m[j] = k
    j = j == 17 and 1 or j + 1
    return k / 2147483647
  end
  local hits = 0
  for i = 1, 50000 do
    local x, y = rand(), rand()
    if x * x + y * y <= 1 then
      hits = hits + 1
    end
  end
  assert(hits > 38000 and hits < 40500)
  return hits
end
return M
