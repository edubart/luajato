-- A number that may be an integer or a float, in a field or an item, that one turn of a loop
-- stores and the next one loads (ljit_v_loop.c, 'vcarrynum'); and sums of a few such items,
-- which are exact without a check each (ljit_v_ir.c, 'vlargest')
local function sum (o, n) for i = 1, n do o.v = o.v + o.k end return o.v end
local function dbl (o, n) for i = 1, n do o.v = o.v + o.v + 1 end return o.v end
local function set (o, x, n) o.v = x for i = 1, n do o.v = o.v + o.v + 1 end return o.v end
local function flt (o, n, x) for i = 1, n do o.v = o.v + x end return o.v end
local function pre (a, b, n) for i = 2, n do a[i] = a[i - 1] + b[i] end return a[n] end
local function down (a, b, n) for i = n, 1, -1 do a[i] = a[i + 1] + b[i] end return a[1] end
local function pref (a, n, x) for i = 2, n do a[i] = a[i - 1] + x end return a[n] end
local function last (a, d, n, x) local s = 0 for i = 2, n do a[i] = a[i - 1] + x; s = s + a[i]; d[i] = i end return s end
local function two (a, n, x) for i = 3, n do a[i] = a[i - 1] + a[i - 2] * x end return a[n] end
local function far (a, w, n, x) for i = 1, n do a[w + i] = a[w + i - 1] + x end return a[w + n] end
local function brk (o, n, m) for i = 1, n do if o.v > m then break end o.v = o.v + o.k end return o.v end
local function half (a, b, n) for i = 2, n do b[i] = (a[i - 1] + a[i]) * 0.5 end return b[n - 1], b[n] end
local function by (a, b, n) for i = 1, n do b[i] = a[i] * 1021 end return b[n - 1], b[n] end
local function three (a, b, n) for i = 2, n - 1 do b[i] = a[i - 1] + 2 * a[i] - a[i + 1] end return b[3], b[4] end
local function mk (n, f) local t = {} for i = 1, n do t[i] = f(i) end return t end
local function some (i) return i % 3 == 0 and i or i + 0.5 end
local big = 1 << 49
local out = print
for r = 1, 60 do  -- (each loop sees both types)
  local print = r % 9 < 2 and out or function () end
  local o = { v = 0, k = 1 }
  print(sum(o, 40)); o.k = 0.5; print(sum(o, 40)); o.v = 0; print(sum(o, 40), flt(o, 40, 1))
  print(flt({ v = 0 }, 40, 0.5), flt({ v = 1 }, 40, 2), dbl({ v = 0.5 }, 9), dbl({ v = r }, 9), set(o, r, 9), set(o, 0.5, 9))
  print(brk({ v = 0, k = r % 2 == 0 and 2 or 0.5 }, 40, 30), brk({ v = 0.5, k = 1 }, 40, 30))
  local a, b = mk(41, some), mk(41, function (i) return r % 2 == 0 and i or some(i) end)
  print(pre(a, b, 40), down(a, b, 40), pref(a, 40, 0.5), last(a, b, 40, 0.5))
  a[1] = 3; print(pref(a, 40, 0.5), last(a, a, 40, 0.5), far(a, 20, 12, 0.5))
  a[1] = r % 2; print(two(a, 20, r % 3 == 0 and 0.5 or 1))
  a = mk(41, some); print(half(a, b, 41)); print(by(a, b, 41)); print(three(a, b, 41))
end
-- integers that no float has, or that wrap around
for _, x in ipairs { big + 1, 2 * big + 1, 16 * big + 1, math.maxinteger - 3, math.mininteger } do
  for r = 1, 99 do dbl({ v = r % 2 == 0 and r or 0.5 }, 30) end
  print(sum({ v = x, k = 1 }, 40), sum({ v = x, k = 0.5 }, 3), dbl({ v = x }, 20), flt({ v = x }, 9, 3), set({ v = 0 }, x, 9))
  local a, b = mk(41, some), mk(41, some)
  a[1] = x; b[1] = x; b[41] = 1; print(pre(a, b, 40), down(b, a, 40))
  a = mk(41, function (i) return i % 2 == 0 and x or i end)
  print(half(a, b, 41)); print(by(a, b, 41)); print(three(a, b, 41))
end
-- where only the check in the loop finds that an index is no item of the array
local function count (p, cur, from, n) for j = from, from + n do cur[j] = (p[j - from] + cur[j - 1] * 3) % 1000 end return cur[from + n] end
local function nums (from) local t = {} for i = 1, 12 do t[i] = some(i) end t[from - 1] = 9 return t end
local p, c = nums(1), nums(1)
for r = 1, 120 do if r % 5 == 0 then p, c = nums(1), nums(1) end count(p, c, 1, 11); p[0] = r % 3 end
print(count(p, c, 1, 11), count(p, nums(1 << 40), 1 << 40, 11), count(p, nums(-(1 << 40)), -(1 << 40), 11), pcall(count, p, c, 1 << 40, 3))
-- a load before the loop goes behind the check of its index, also where a store is first
local function early (t, o, w, x, n)
  local z = t[1] + w
  if x == 0 then return z end
  o.s = x
  while n > 0 do t[w] = t[w] + x; n = n - 1 end
  return z
end
local t, o
for r = 1, 1000 do
  if r % 7 == 1 then
    t, o = mk(40, some), {s = 0}
    t[0] = 1
  end
  early(t, o, r % 20 + 1, r % 3 == 0 and 1 or 0.5, r % 3 + 1)
end
print(pcall(early, t, o, 1 << 40, 0.5, 2)); t[1 << 40] = 5
print(early(t, o, 1 << 40, 0.5, 2), t[1 << 40])
