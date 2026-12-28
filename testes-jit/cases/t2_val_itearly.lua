-- tier 2, by the usual thresholds: a function that makes its iterator is compiled at its
-- start, where the iterator's slot has what earlier calls left there: values of other types,
-- other iterators, and calls that end before the loop
local function noise (k)  -- leaves other values in the slots of the next call
  local a, b, c, d, e = k, k + 0.5, "s" .. k, {k}, noise
  return a + b + #c + #d
end
local function count (n, kind)
  if n < 0 then return -1 end
  local i, s = 0, 0
  local it
  if kind == 1 then it = function () i = i + 1; if i <= n then return i, i * 2 end end
  elseif kind == 2 then it = function (_, c) c = (c or 0) + 1; if c <= n then return c, c end end
  else it = setmetatable({}, {__call = function () i = i + 1; if i <= n then return i, "x" end end}) end
  for a, b in it do s = s + a * #tostring(b) end
  return s
end
local s = 0
for k = 1, 1200 do s = s + noise(k) + count(20, k < 900 and 1 or k % 3 + 1) end
print(s, count(-1, 1), count(0, 2), count(5, 3))
print(pcall(count, 3, 1), pcall(count, "x", 1))
