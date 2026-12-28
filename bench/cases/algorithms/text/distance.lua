-- holdout
local M = {}
function M.levenshtein()
  return require("string.distance.levenshtein")(("transposition"):rep(12), ("transition"):rep(15))
end
function M.hamming()
  return require("string.distance.hamming")(("ABABC"):rep(5000), ("ABAAC"):rep(5000))
end
return M
