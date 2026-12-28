-- holdout
-- train: cycle zip chain filter_map partition
local M = {}
local f = require("fun")
function M.filter_map()
  return f.range(1, 6000)
    :filter(function(x)
      return x % 3 == 0
    end)
    :map(function(x)
      return x * x
    end)
    :sum()
end
function M.zip()
  local s = 0
  for _, a, b in f.zip(f.range(1, 5000), f.range(5000, 1, -1)) do
    s = s + a * b
  end
  return s
end
function M.cycle()
  return f.cycle({ 1, 3, 5, 7, 11 }):take(10000):sum()
end
function M.enumerate()
  local t = f.range(1, 3000)
    :map(function(i)
      return i % 17
    end)
    :totable()
  local s = 0
  for _, i, a in f.enumerate(t) do
    s = s + i * a
  end
  return s
end
function M.chain()
  return f.chain(f.range(1, 4000), f.duplicate(3):take(4000)):foldl(function(a, b)
    return a + b
  end, 0)
end
function M.partition()
  local a, b = f.range(1, 4000):partition(function(x)
    return x % 5 == 0
  end)
  return a:sum() - b:sum()
end
return M
