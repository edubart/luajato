-- A field, an item, a global or an outer variable that each turn of a loop reads and
-- stores stays in a register (ljit_v_loop.c, 'vcarry')
local up, uf = 0, 0.5
local function sum (o, n, x) for i = 1, n do o.v = o.v + i * x end return o.v end
local function back (o, n) for i = n, 1, -1 do o.v = o.v - i end return o.v end
local function twice (o, n) for i = 1, n do o.v = o.v + i; o.v = o.v * 2 % 1021 end return o.v end
local function item (a, n) for i = 1, n do a[2] = a[2] + i end return a[2] end
local function key (o, k, n) for i = 1, n do o[k] = o[k] + i end return o[k] end
local function outer (n) for i = 1, n do up = up + i; uf = uf + i end return up, uf end
local function while_ (o, n) local i = 0 while i < n do i = i + 1; o.v = o.v + i end return o.v end
local function glob (n) for i = 1, n do Glob = Glob + i end return Glob end
local function nest (o, n) for i = 1, n do for j = 1, i do o.v = o.v + j end o.v = o.v + 1 end return o.v end
-- (these keep to memory: another object, a store on one way only, another type)
local function alias (o, q, n) for i = 1, n do o.v = o.v + 1; q.v = q.v + 2 end return o.v, q.v end
local function alias2 (o, q, n) for i = 1, n do q.v = q.v + 2; o.v = o.v + 1 end return o.v, q.v end
local function cond (o, n) for i = 1, n do if i % 3 == 0 then o.v = o.v + i end end return o.v end
local function late (o, n, x) for i = 1, n do if i == 30 then o.v = o.v + x else o.v = o.v + 1 end end return o.v end
local function other (o, n) local s = 0 for i = 1, n do s = s + o.v; o.v = i end return s, o.v end
local function moves (l, n) local o = l[1] for i = 1, n do o.v = o.v + i; o = l[i % #l + 1] end return l[1].v, l[2].v end
local function brk (o, n, m) for i = 1, n do o.v = o.v + i; if o.v > m then break end end return o.v end
local function err (o, n) for i = 1, n do o.v = o.v + i; if i == n then o.v = o.v + o.w end end end
local function drops (o, n) for i = 1, n do o.v = o.v + i; if i == n then o.v = nil end end return o.v end
local function new (n) local s = 0 for i = 1, n do local o = { v = i }; for j = 1, 3 do o.v = o.v + j end s = s + o.v end return s end
local mt = { __index = function (t, k) return 7 end }
Glob = 0
for r = 1, 12 do
  local x = r > 6 and 0.5 or 1
  local o, q = { v = 0, k = 1 }, { v = x }
  print(sum(o, 50, 1), sum(q, 50, x), sum(o, 0, 1), back(o, 40), twice(o, 40), while_(q, 40), nest(q, 9))
  print(item({ 1, 2, 3 }, 50), item({ 1, 2 * x }, 50), key({ v = 1 }, "v", 50), key({ 5, 6, 7 }, 3, 50), outer(40))
  print(glob(50), alias(o, q, 50), alias(o, o, 50), alias2(o, q, 50), alias2(q, q, 50))
  print(cond(o, 50), late(o, 50, x), late(o, 50, 1), other(o, 50), brk(o, 50, 300 * r), new(30))
  print(moves({ o, q }, 50), pcall(err, { v = 1 }, 40)); print(drops({ v = x }, 40))
  print(sum(setmetatable({ v = 1 }, mt), 40, x), pcall(sum, setmetatable({}, mt), 40, x), pcall(sum, {}, 3, 1))
end
-- what others see of it: a hook, and a coroutine left in the loop
local o = { v = 0 }
local function yields (o, n) for i = 1, n do o.v = o.v + i; if i % 25 == 0 then coroutine.yield(o.v) end end end
for r = 1, 5 do for _ in coroutine.wrap(yields), o, 100 do o.v = o.v + 1; if o.v > 1e9 then break end end print(o.v) end
local seen = 0
debug.sethook(function () assert(o.v >= seen); seen = o.v end, "", 1000)
for r = 1, 20 do sum(o, 500, 1) end
debug.sethook()
print(o.v)
-- where only the check in the loop finds that an index is no item of the array
local function count (p, cur, from, n) for j = from, from + n do cur[j] = (p[j - from] + cur[j - 1] * 3) % 1000 end return cur[from + n] end
local function ints (from) local t = {} for i = 1, 12 do t[i] = i end t[from - 1] = 9 return t end
local p, c = ints(1), ints(1)
for r = 1, 80 do count(p, c, 1, 11); p[0] = r % 3 end
print(count(p, c, 1, 11), count(p, ints(1 << 40), 1 << 40, 11), count(p, ints(-(1 << 40)), -(1 << 40), 11), pcall(count, p, c, 1 << 40, 3))
-- beside many other values that change
local function many (t, n)
  local a, b, c, d, e = 1, 2, 3, 4, 5
  for i = 1, n do a = a + i; b = b ~ a; c = c + (b & 7); d = d + (c | i); e = e ~ d; t.n = t.n + 1 end
  return a, b, c, d, e, t.n
end
for r = 1, 40 do many({ n = 0 }, 50) end
print(many({ n = 5 }, 99)); print(many({ n = math.maxinteger }, 3)); print(many({ n = 0.5 }, 99))
