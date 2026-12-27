-- tier 2: a check fails in the iterator of a loop, while the slots of the loop's variables
-- hold the function and the arguments of that call: these do not count as types of the variables
-- threshold: 20
-- decide: compiled 8, rejected 0; entries 56; deopts 8;
local a = {}
for i = 1, 100 do a[i] = i end
local function odd (t, i)
  repeat i = i + 1 until i > #t or t[i] % 2 == 1
  if t[i] then return i, t[i] end
end
local function run ()
  local s = 0
  for i, v in odd, a, 0 do s = s + i * v end
  return s
end
local s = 0
for _ = 1, 200 do s = s + run() end
print(s)
