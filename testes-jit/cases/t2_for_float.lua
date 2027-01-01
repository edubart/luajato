-- 'for' loops that count in floats: up and down, with steps that are constants or not, change
-- their sign or are no number, limits that are no number or infinite, no turn at all
-- threshold: 64
-- decide: rejected 0;

local function sum (a, b, h)
  local s, n = 0.0, 0
  for x = a, b, h do
    s = s + x; n = n + 1
    if n == 50 then break end
  end
  return s, n
end

local nan, inf = 0/0, math.huge
local function round (a, b, h, times)
  local s, n
  for i = 1, times do s, n = sum(a, b, h) end
  print(a, b, h == h and h or "nan", s == s and s or "nan", n)
end
round(0.0, 1.0, 0.1, 300)
round(1.0, 0.0, -0.1, 300)       -- the other way
round(0.0, 1.0, 0.1, 300)
round(1, 2, 0.25, 100)           -- an integer start and limit
round(1.5, 9, 1, 100)            -- an integer step
round(2.0, 1.0, 0.5, 100)        -- no turn
round(1.0, 1.0, 0.5, 100)        -- one
round(1.0, 1.0, -0.5, 100)
round(0.0, 1.0, nan, 100)
round(nan, 1.0, 1.0, 100)
round(0.0, inf, 1e300, 100)
round(0.0, -inf, -1.0, 100)
round(2.0^53, 2.0^53 + 4, 1.0, 100)  -- a step that adds nothing
print(pcall(sum, 0.0, 1.0, 0.0))
print(pcall(sum, 0.0, 1.0, -0.0))
print(select(2, pcall(sum, 0.0, {}, 1.0)))

-- the sign of the step changes from run to run
local function ways (n, h) local s = 0.0 for x = -n * h, n * h, h do s = s + x * x end return s end
local all = 0.0
for i = 1, 200 do all = all + ways(20, i % 2 == 0 and 0.5 or -0.5) end
print(all)

-- in a region that stores everything
local function calls (a, b, h, f)
  local s = 0.0
  for x = a, b, h do s = s + f(x) end
  return s
end
for i = 1, 100 do all = all + calls(0.0, 5.0, 0.5, i % 2 == 0 and math.floor or tostring) end
print(all)

-- the debug library makes the step 0: that is downwards
local function zero (b, h)
  local n = 0
  for x = 0.0, b, h do
    n = n + 1
    if b == 6.0 then debug.setlocal(1, 5, 0.0) end
    if n == 20 then break end
  end
  return n
end
for i = 1, 200 do zero(5.0, 0.5) end
for i = 1, 200 do all = all + zero(6.0, 0.5) end
print(all, zero(6.0, 0.5))

-- in one region with the loops around them, with constant steps
local function nested (n, m)
  local s, k = 0.0, 0
  for i = 1, n do
    for x = 0.0, 1.0, 0.25 do
      for y = x, -m, -0.5 do s = s + x * y; k = k + 1 end
      if x == 0.5 and i % 3 == 0 then goto next end
      s = s - x
    end
    ::next::
  end
  return s, k
end
for i = 1, 5 do print(nested(300, i / 2)) end

-- limits that are never reached: no number, or known only here
local n = 0
for r = 1, 300 do for x = 0.0, nan, 0.5 do n = n + 1 end end
for r = 1, 300 do for x = 1.0, 0.5 do n = n + 1 end end
print(n)

-- the variable is a copy, and closures keep it
local fs = {}
for r = 1, 100 do
  for x = 0.5, 2.5 do
    local y <const> = x
    if r == 100 then fs[#fs + 1] = function () return x + y end end
  end
end
for _, f in ipairs(fs) do io.write(f(), " ") end
print()

-- what is seen of the loop from outside
local co = coroutine.wrap(function ()
  for r = 1, 100 do for x = 0.0, 1.0, 0.5 do if r > 98 then coroutine.yield(x) end end end
end)
for i = 1, 6 do io.write(co(), " ") end
print()

-- a function that is a loop itself, by its tail call, with floats where a 'for' has its slots
local function again (a, b, c, n)
  if n == 0 then return a, b, c end
  return again(a + b, b + 0.5, c, n - 1)
end
for i = 1, 300 do again(1.0, 2.0, 3.0, 100) end
print(again(1.0, 2.0, 3.0, 100))
