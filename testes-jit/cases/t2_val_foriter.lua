-- tier 2: generic loops within loops over iterators that a call makes: closures without and
-- with variables of their own, ends that only the value shows, a value to be closed
local function down (t)
  return function (t, i) i = i - 1 if i > 0 then return i, t[i] end end, t, #t + 1
end
local function range (n) local i = 0 return function () i = i + 1 if i <= n then return i end end end
local function vals (t) local i = 0 return function () i = i + 1 return t[i] end end
local function pairsof (t)
  local i = 0
  return function () i = i + 1; local v = t[i]; return v, i, v and v ~= 3 end
end
local closed = 0
local guard = setmetatable({}, {__close = function () closed = closed + 1 end})
local function closing (n, c) return function (n, i) if i < n then return i + 1 end end, n, 0, c end

local list, mixed, empty, bools = {}, {}, {}, {}
for i = 1, 10 do
  list[i] = i; mixed[i] = i % 3 == 0 and 'x' or i % 3 == 1 and i + 0.5 or i; bools[i] = i < 9
end
local function num (x) return tonumber(x) or 1 end

local function sum (n, iter, arg, stop)
  local s = 0
  for j = 1, n do
    for v, w in iter(arg) do
      s = s + num(v) + (w and num(w) or 0)
      if stop and s % 7 == 3 then break end
    end
  end
  return s
end
local function direct (n, t)  -- (each loop with its own iterator)
  local s = 0
  for j = 1, n do
    for k, v in down(t) do s = s + k * v end
    for v in range(j % 4) do s = s + v end
    for v in vals(t) do s = s + v end
    for v, i, b in pairsof(t) do if b then s = s + v * i end end
    for v in vals(empty) do s = s + v end
  end
  return s
end
for _ = 1, 3 do
  print(sum(100, down, list), sum(100, range, 7), sum(100, vals, list), sum(100, pairsof, list))
  print(sum(100, vals, mixed), sum(100, vals, bools), sum(100, vals, empty), sum(100, down, mixed))
  print(sum(100, range, 9, true), sum(100, vals, mixed, true))
  print(direct(200, list))
end

local function toclose (n, c)
  local s = 0
  for j = 1, n do
    for v in closing(j % 5, c(j)) do s = s + v end
  end
  return s
end
print(toclose(200, function () end), closed)
print(toclose(200, function (j) if j > 150 then return guard end end), closed)
print(toclose(200, function () return guard end), closed)

local kept = {}
local function keep (n)  -- (the iterator is needed after the loop)
  local s = 0
  for j = 1, n do
    local f, a, b = down(list)
    for k, v in f, a, b do s = s + v end
    if j % 50 == 0 then kept[#kept + 1] = f end
  end
  return s
end
print(keep(200), #kept, kept[1] ~= kept[2] or 'one', kept[4](list, 3))
print(pcall(sum, 200, vals, setmetatable({}, {__index = function (t, i)
  if i > 5 then error('end', 0) end return i end})))
local co = coroutine.wrap(function ()
  for j = 1, 100 do for v in range(3) do coroutine.yield(v) end end
end)
local s = 0
for v in co do s = s + v end
print(s)
