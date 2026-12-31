-- a function called often with a loop up to 'math.huge', which it reads just before (a float in
-- the slot of the count): no entry fails, and the loop is not refused as one in floats
-- threshold: 64
-- decide: candidates 2, compiled 3, rejected 0;
local l, s, k = {}, 0, 0
for i = 1, 30 do l[i] = i * i end
local function first()
  local x = k % 25 + 1
  k = k + 1
  x = x * x
  for i = 1, math.huge do
    local y = l[i]
    if y == nil or y == x then s = s + i return end
  end
end
string.gsub(("."):rep(2000), ".", first)  -- (so that no loop inlines it)
print(s)
