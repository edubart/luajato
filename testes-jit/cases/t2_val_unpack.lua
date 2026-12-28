-- table.unpack of a list with as many items as are wanted, or as the one that was seen;
-- next(t) (ljit_v_lib.c, 'vunpack', luaJ_f_next)
-- (the only test known to notice t2.val.unpackmax)
local unpack = table.unpack
local function show (...) return table.concat({ select("#", ...), tostring((...)) }, ":") end
local function three (t, n) local s = 0 for i = 1, n do local a, b, c = unpack(t); s = s + a * b + (c or 100) end return s end
local function from (t, i, n) local s = 0 for k = 1, n do local a, b = unpack(t, i); s = s + a * 2 + b end return s end
local function range (t, i, j, n) local r for k = 1, n do local a, b, c, d = unpack(t, i, j); r = tostring(a) .. tostring(b) .. tostring(c) .. tostring(d) end return r end
local function slide (t, n) local s = 0 for k = 1, n do local a, b = unpack(t, k, k + 1); s = s + a * b end return s end
local function add (a, b, c) return a + b * (c or 1) end
local function open (t, n) local s = 0 for i = 1, n do s = s + add(unpack(t)) + math.max(unpack(t)) end return s end
local function openr (t, n) local s = 0 for i = 1, n do s = s + add(unpack(t, 1, 2)) + add(1, unpack(t, 2, 3)) end return s end
local function tail (t) return unpack(t) end
local function tail2 (t) return add(unpack(t, 1, 3)) end
local function list (t, n) local r for i = 1, n do r = { unpack(t) } end return #r, r[1] end
local function new (n) local s = 0 for i = 1, n do local a, b = unpack { i, i + 1 }; s = s + a * b end return s end
local function none (t, n) local k = 0 for i = 1, n do unpack(t); local a = unpack(t, 3, 2); if a == nil then k = k + 1 end end return k end
local prox = setmetatable({ 1, 2 }, { __index = function (_, k) return k * 10 end })
local len = setmetatable({ 1, 2, 3 }, { __len = function () return 2 end })
for r = 1, 12 do
  print(three({ 1, 2, 3 }, 30), three({ 1.5, 2, 3 }, 30), three({ 1, 2 }, 30), three({ 1, 2, nil, 4 }, 3), three({ 4, 5, 6, 7 }, 30))
  print(from({ 1, 2, 3, 4 }, 2, 30), from({ 1, 2, 3 }, 2.0, 30), range({ "a", 1, 2.5, true, {} and false }, 1, 4, 30), range({ 1, 2 }, 1, 4, 30), range({ 1, 2, 3, 4, 5, 6 }, 2, 6, 30))
  print(slide({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 }, 10), pcall(slide, { 1, 2, 3 }, 10), open({ 1, 2, 3 }, 30), open({ 1, 2, 3, 4 }, 30), open({ 5, 6 }, 30))
  print(openr({ 1, 2, 3 }, 30), show(tail { 1, 2, 3 }), show(tail {}), show(tail { nil, 2 }), tail2 { 1, 2, 3 }, list({ 7, 8 }, 9), new(40), none({ 1, 2 }, 30))
  print(range(prox, 1, 4, 20), three(len, 20), three(prox, 20), range(len, 1, 3, 20))
  print(pcall(three, {}, 3), pcall(three, nil, 3), pcall(range, { 1 }, 1, 1e8, 1), pcall(range, { 1 }, {}, 2, 1), pcall(range, { 1 }, math.mininteger, math.maxinteger, 1))
end

local function empty (t, n) local k = 0 for i = 1, n do if next(t) == nil then k = k + 1 end if not next(t) then k = k + 100 end end return k end
local function first (t, n) local r for i = 1, n do local k, v = next(t); r = tostring(k) .. "=" .. tostring(v) end return r end
local function drain (n) local t, c = {}, 0 for i = 1, n do t[i] = i; t["k" .. i] = i end while next(t) do local k, v = next(t); t[k] = nil; c = c + v end return c end
local function keys (t) return next(t) end
for r = 1, 12 do
  print(empty({}, 30), empty({ 1 }, 30), empty({ x = 1 }, 30), empty({ nil, nil, 3 }, 30), empty(setmetatable({}, { __index = { 1 } }), 30))
  print(first({ 5 }, 30), first({ x = "y" }, 30), first({ [1.5] = false }, 30), first({}, 30), first({ false }, 30), drain(20), keys { a = 1 }, keys {}, pcall(empty, nil, 1), pcall(empty, 5, 1))
end
-- the ends of the integers, and more results than there may be
local big = { [math.maxinteger] = "max", [math.mininteger] = "min", 1, 2 }
local function pair (t, i, n) local r for k = 1, n do local a, b = unpack(t, i, i + 1); r = tostring(a) .. tostring(b) end return r end
local function one (t, n) local r for k = 1, n do local a = unpack(t); r = a end return r end
local long = {} for i = 1, 300 do long[i] = i end
for r = 1, 12 do
  print(pair(big, 1, 20), pair(big, math.maxinteger - 1, 20), pair(big, math.maxinteger, 20), pair(big, math.mininteger, 20), one(long, 20), one({ 4 }, 20))
end
local vast = {} for i = 1, 1100000 do vast[i] = i end
print(pcall(one, long, 20), pcall(one, vast, 20))
-- an item far outside of the array, read before a loop
local function far (t, n) for i = 1, n do t[1 << 26] = (t[1 << 26] or 0) + i end return t[1 << 26] end
local function far2 (t, n) for i = 1, n do t.n = t.n + 1; t[1 << 26] = t[1 << 26] + i; t["k" .. i % 9] = i end return t[1 << 26] end
for r = 1, 12 do print(far({}, 40), far({ [1 << 26] = 5 }, 40), far2({ 1, 2, n = 0, [1 << 26] = 5 }, 40)) end
