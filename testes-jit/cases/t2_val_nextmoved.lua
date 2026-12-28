-- a new key in the table that a loop over 'next' reads moves another one from its place, here
-- that of the current turn (t2.val.nextmoved): equal tables have to give the same count.
-- (Integers: the order of string keys changes from run to run)
local function count (t, new)
  local n = 0
  for k in next, t do
    n = n + 1
    if n == 2 then t[new] = 1 end
  end
  return n
end
local function make (a, b, c) local t = {}; t[a] = 1; t[b] = 1; t[c] = 1; return t end
local n, bad = count(make(1002, 1005, 1008), 1004), 0
for q = 1, 400 do
  if count(make(1002, 1005, 1008), 1004) ~= n then bad = bad + 1 end
end
print(n, bad)
