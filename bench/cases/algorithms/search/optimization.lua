-- holdout
local M = {}
function M.coin_change()
  local coins = require("misc.coin_change")(1793, { 1, 3, 7, 19, 25, 71 })
  local s = 0
  for _, v in ipairs(coins) do
    s = s + v
  end
  assert(s == 1793)
  return #coins
end
function M.intervals()
  local slots = {}
  for i = 1, 2500 do
    local t = i * 73 % 2503
    slots[i] = { from = t - 1 - i % 33, to = t }
  end
  local chosen = require("misc.interval_scheduling")(slots)
  for i = 2, #chosen do
    assert(chosen[i].from >= chosen[i - 1].to)
  end
  return #chosen
end
function M.knapsack()
  local a = {}
  for i = 1, 1500 do
    a[i] = { profit = i % 91 + 1, weight = i % 33 + 1 }
  end
  local solve = require("knapsack.fractional_knapsack")(a)
  local p = 0
  for capacity = 1000, 9000, 1000 do
    p = p + solve(capacity)
  end
  return ("%.6f"):format(p)
end
return M
