-- Calls of functions that were made after the region began, and operands whose registers
-- held something else then (ljit_v_lower.c, 'vhasmeta')
local function find (l, v, lt)
  lt = lt or function (a, b) return a < b end
  local lo, hi = 1, #l
  while lo <= hi do
    local m = (lo + hi) // 2
    if lt(v, l[m]) then hi = m - 1 elseif lt(l[m], v) then lo = m + 1 else return m end
  end
  return -lo
end
local l = {} for i = 1, 200 do l[i] = 2 * i end
local function all (n, lt) local s = 0 for i = 1, n do s = s * 3 % 100003 + find(l, i, lt) end return s end
local function gt (a, b) return a > b end
local function each (n, f) f = f or function (x) return x + n end local s = 0 for i = 1, n do s = s + f(i) end return s end
local function tail (n) local f = function (x) return x * n end return f(n) end
local function several (n) local s = 0 for i = 1, n do local f = i % 2 == 0 and function (x) return x + i end or function (x) return x - i end s = s + f(1) end return s end
local function cfn (n, f) f = f or math.abs local s = 0 for i = 1, n do s = s + f(-i) end return s end
local function callable (n) local f = setmetatable({}, { __call = function (_, x) return x + n end }) local s = 0 for i = 1, n do s = s + f(i) end return s end
local function bad (n, f) if n > 5 then f = function (x) return x + nil end end return f(1) end
for r = 1, 40 do
  local a, b = all(60), all(60, r % 7 == 0 and gt or nil)
  if r % 4 == 0 then
    print(a, b, each(30), each(30, function (x) return x // 2 end), tail(r), several(20), cfn(20), cfn(20, function (x) return x end))
    print(callable(20), pcall(bad, 9), pcall(bad, 1, 5), pcall(bad, 2), pcall(bad, 1, type))
  end
  if r == 20 then collectgarbage() end
end
-- operands whose registers still hold something else, or that are nil in a turn
local function ops (t, n) local s = 0 for i = 1, n do local k = tostring(i); local x = t[i] if x then s = s + -x + (x & 1) * 2 - x % 3 end end return s end
local function steps (n)
  local function odd (t, i) repeat i = i + 1 until i > #t or t[i] % 2 == 1 if t[i] then return i, t[i] end end
  local s = 0 for i, v in odd, l, 0 do s = s + i * v end
  for i, v in odd, { 1, 2, 3, 4, 5 }, 0 do s = s + i * v end return s
end
for r = 1, 40 do local x, y = ops({ 1, 2, nil, 4, 5, 6, false, 8 }, 12), steps(3) if r % 8 == 0 then print(x, y) end end
print(pcall(function () for i = 1, 100 do local a = i > 90 and {} or i; local b = -a end end))
