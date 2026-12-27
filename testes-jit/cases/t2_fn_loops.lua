-- a function with a loop, inlined twice at different slots: what the closure that it calls
-- writes the first time is another slot of the second ('up' in ljit_v_scan.c)
local src = [[
local each, st, st2, inner = ...
local S, U = 0, 0
for c = 1, 60 do
  do
    local %s = %s
    each(20, st, function (i) %s = %s + i end)
    S = S + %s
  end
  each(14, st2, function (i) S = S + i * 3; S = S + i * c; U = (U + S) %% 1000003 end)
  inner(function (i) U = U + i end)
end
return S, U]]
local function each (n, st, f) for i = 1, n, st do f(i) end end
local function down (n, st, f) for i = n, 1, -st do f(i) end end
local function twice (n, st, f) for i = 1, n, st do for k = 1, 2, st do f(i + k) end end end
for k, e in ipairs{each, down, twice} do
  for n = 1, 12 do
    local v, x = {}, {}
    for i = 1, n do v[i], x[i] = "v" .. i, i end
    local last = v[n]
    local f = assert(load(src:format(table.concat(v, ", "), table.concat(x, ", "), last, last, last)))
    print(k, n, f(e, tonumber("1"), tonumber("4"), function (g) e(3, 1, g) end))
  end
end

-- so that this slot is the step of the second loop, which changes while a region runs
for m = 5, 8 do for late = 0, 1 do
  local v = {}
  for i = 1, m do v[i] = "local v" .. i .. " = " .. i end
  local w = "v" .. m - late
  local f = load(([[
    local function each (n, st, f) for i = 1, n, st do f(i) end end
    local S, U = 0, 0
    return function (a, b)
      S = 0
      do %s; each(20, a, function (i) W = W + i end) S = S + W end
      each(14, b, function (i) S = S + i * 3 end)
      do local q, r, x, y, z = 1, 2, 3, 4, 5
        each(9, b, function (i) r = r + i; z = z + r end)
        U = (U + q + r + x + y + z) %% 1000003 end
      return S, U
    end]]):format(table.concat(v, " ")):gsub("W", w))()
  local x, y = 0
  for r = 1, 60 do
    local p, q = f(r > 40 and r % 3 + 1 or 1, r > 50 and 2 or 4)
    x = x * 3 % 100003 + p; y = q
  end
  print(m, late, x, y)
end end

-- a closure that is there after the loop, with what a turn knew: the index, one by it, sums
local function K (x) return function (y) return x + y end end
local after = {}
function after.index (n) local f; for i = 1, n do f = K(i); f(1) end return f(0) end
function after.off (n) local f; for i = 1, n do f = K(i + 5); f(1) end return f(0) end
function after.down (n) local f; for i = n, 1, -2 do f = K(i); f(1) end return f(0) end
function after.sum (n) local f; local s = 0; for i = 1, n do f = K(s); f(1); s = s + 1.5 end return f(0) end
function after.brk (n) local f; for i = 1, n do f = K(i); f(1); if i > 4 then break end end return f(0) end
function after.two (n) local f; for i = 1, n do local g = K(i); f = K(g(1)); f(1) end return f(0) end
function after.nested (n)
  local f; for j = 1, 3 do for i = 1, n do f = K(i); f(1) end end return f(0)
end
function after.ipairs (n)
  local t, f = {}, nil; for i = 1, n do t[i] = i end
  for i, x in ipairs(t) do f = K(i); f(1) end return f(0)
end
function after.while_ (n) local f, i = nil, 1; while i <= n do f = K(i); f(1); i = i + 1 end return f(0) end
function after.exit (n)
  local f; for i = 1, n do f = K(i); f(1) end
  return f(n == 7 and "2" or 2)
end
for _, k in ipairs{"index", "off", "down", "sum", "brk", "two", "nested", "ipairs", "while_", "exit"} do
  local f, s = after[k], 0
  for c = 1, 400 do s = s * 3 % 100003 + f(c % 6 + 2) end
  print(k, s)
end
