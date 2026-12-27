-- The remainder by a constant of values that look small (an index, a length, a byte, a
-- remainder, a mask) and those that are not: negative, from 2^32 on, and wrapped around.
local M = math.maxinteger
local function index (from, to)
  local s, x = 0, 0
  for i = from, to do
    s = s + i % 7 + (i - 1) % 1000003 * 3 + (i * i + 5) % 4294967295 + i * 4096 % 4294967291
    x = x ~ (i * i * i) % 10 ~ (i | 64) % 9 ~ (i & 255) % 100 ~ (i & 65535) % 99 ~ ~i % 7 ~ (i ~ 3) % 641 ~ i % 4294967297 ~
        i % 6917529027641081856 ~ i % 6700417
  end
  return s, x
end
local function sums (t, str)
  local h, g, b = 7, 1, 0
  for i = 1, #str do
    h = (h * 31 + str:byte(i)) % 1000003
    g = (g * 48271) % 2147483647
    b = b + (#t + i) % 11 + (#t - 5) % 3
  end
  return h, g, b
end
local function begun (n)  -- a value of either way, and one that began before the loop
  local a, r = 3, 0
  for i = 1, n do
    local v = i % 2 == 0 and 5 or a
    a = (v + a * 3) % 12289
    r = r + a % 5
  end
  return a, r
end
for k = 1, 60 do
  print(index(1, 60), index(-60, 60), index(k * 4294967 - 9, k * 4294967 + 9))
end
for k = 29, 34 do print(index((1 << k) - 40, (1 << k) + 40)) end
print(index(M - 50, M)); print(index(math.mininteger, math.mininteger + 50))
print(index(4294967295 * 1000 - 5, 4294967295 * 1000 + 5))
local s = ("The remainder, \0\255 and so on."):rep(9)
for k = 1, 60 do print(sums({k, 2, k}, s:sub(k))) print(begun(k * 3)) end
