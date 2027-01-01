-- A loop that ends by 'break' or 'return' did not run the turns that were left: a check that
-- fails in each run of it is not rare, and gets its version.
-- threshold: 200
-- decide: compiled 19, rejected 0
local O = setmetatable({v = 0.5}, {__add = function (a, b) return a + b.v end})
local t = {1, 2, 3, 4, 5, 6, 7, 8}
local function sum (n)
  local s = 0
  for i = 1, 1000 do
    s = s + t[i]
    if i == n then break end
  end
  return s
end
for _ = 1, 100 do sum(8) end
t[4] = O
local s = 0
for _ = 1, 20000 do s = s + sum(8) end
print(s)
