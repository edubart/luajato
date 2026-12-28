-- decide: rejected 1;
-- A known function gets a table that nothing else has, by a real call: where that is made, the
-- slot of the function is no value any more (the caller had no region: "v:dead").
local function merge (t, a, b, n)
  local i, j = 1, 1
  while i <= #a and j <= #b do
    if a[i] < b[j] then t[n + i + j - 1] = a[i]; i = i + 1 else t[n + i + j - 1] = b[j]; j = j + 1 end
  end
  for k = 0, #a - i do t[n + i + j - 1 + k] = a[i + k] end
  for k = 0, #b - j do t[n + i + j - 1 + k] = b[j + k] end
end
local function sort (t, list, lo, hi)
  if lo == hi then t[1] = list[lo] end
  if lo >= hi then return end
  local mid = (lo + hi) // 2
  local l = {}
  sort(l, list, lo, mid)
  local r = {}
  sort(r, list, mid + 1, hi)
  merge(t, l, r, 0)
end
for n = 1, 60 do
  local list, t = {}, {}
  for i = 1, n do list[i] = i * 37 % 61 end
  sort(t, list, 1, n)
  if n % 10 == 0 then print(n, table.concat(t, " ")) end
end
