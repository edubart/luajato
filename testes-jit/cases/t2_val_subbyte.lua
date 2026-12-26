-- tier 2: s:sub(i, j):byte(k) reads the byte of 's' and may not make the slice: slices that
-- begin before the string, at its end or behind it, bytes behind the slice, slices of slices,
-- stores between the two calls (not done twice when a check fails), slices needed afterwards
local text = ("abcdefghijklmnopqrstuvwxyz\0\255"):rep(6)
local n = #text
local tests = {
  plain = function (i) local w = text:sub(i, i + 3); return w:byte(2) end,
  first = function (i) return text:sub(i, i + 60):byte() end,
  last = function (i) return text:sub(i, i + 60):byte(61) end,
  behind = function (i) return text:sub(i, i + 3):byte(5) end,
  rest = function (i) return text:sub(i):byte(3) end,
  shifted = function (i) return text:sub(i + 2, i + 5):byte(4) end,
  back = function (i) return text:sub(i, i + 3):byte(-1) end,
  zero = function (i) return text:sub(i, i + 3):byte(0) end,
  empty = function (i) return text:sub(i, i - 1):byte(1) end,
  less = function (i) return text:sub(i, i - 4):byte(1) end,
  fixed = function (i) return text:sub(3, i):byte(2) end,
  const = function (i) return text:sub(5, 9):byte(3) + i end,
  twice = function (i) return text:sub(i, i + 50):sub(3, 9):byte(4) end,
  both = function (i) local w = text:sub(i, i + 3); return w:byte(1), w:byte(4) end,
  kept = function (i) local w = text:sub(i, i + 3); return w:byte(2), w end,
}
tests.huge = load('local t = ...; return function (i) return t:sub(i, i + 0x7fffffffffffffff):byte(2) end')(text)
local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
local function show (r, a, b)
  local h = (r[1] * 31 + (a or 7)) % 1000003
  r[1] = b and (h * 31 + (type(b) == "string" and #b * 256 + (b:byte(-1) or 1) or b)) % 1000003 or h
end
for _, name in ipairs(names) do
  local r = {0}
  -- a loop of its own for each, at first where all is there, then around both ends
  local run = load([[local f, show, r = ...
    return function (a, z) for i = a, z do show(r, f(i)) end return r[1] end]])(tests[name], show, r)
  for _ = 1, 40 do run(1, 90) end
  print(name, r[1], run(-6, 3), run(n - 63, n + 3), run(-n - 4, -n + 4), run(1, n))
  print(pcall(run, math.maxinteger - 5, math.maxinteger))
  for _ = 1, 40 do run(-6, 3); run(n - 5, n + 3) end
  print(r[1])
end

-- what is stored between the two is stored once
local log, count = {}, 0
local function stores (a, z)
  local sum = 0
  for i = a, z do
    local w = text:sub(i, i + 7)
    log[#log + 1] = i; count = count + 1
    sum = sum + (w:byte(8) or 1000)
  end
  return sum
end
for _ = 1, 60 do stores(1, 90) end
print(stores(1, n + 5), stores(-9, 5), #log, count)

-- in a loop itself, with what the slice is of changing
local function scan (s, k)
  local sum = 0
  for i = 1, #s do
    local w = s:sub(i, i + 9)
    local b = w:byte(3)
    if b then sum = sum + b * i end
    if i % k == 0 then sum = sum + #w end
  end
  return sum
end
for _ = 1, 60 do scan(text, 7) end
print(scan(text, 7), scan("abcdefghijkl", 2), scan("", 1), scan("ab", 1), scan(text:rep(5), 100))
