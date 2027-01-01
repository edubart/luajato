-- tier 2: a loop over the function that a call gives, within a loop, is in the region of that
-- decide: rejected 0; entries 4033; deopts 0;
local function range (n) local i = 0 return function () i = i + 1 if i <= n then return i end end end
local function sum (n)
  local s = 0
  for j = 1, n do
    for v in range(4) do s = s + v end
  end
  return s
end
for i = 1, 30 do sum(100) end
print(sum(1000))
