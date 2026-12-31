-- loops that count in integers up to a float: 'math.huge' and others beyond all integers, NaN,
-- and limits that change once a region counts on one of them
-- threshold: 64
local huge = math.huge
local M, m = math.maxinteger, math.mininteger

local function up(l, lim, step)
  local s = 0
  for i = 1, lim, step do s = s + (l[i] or 0) if i >= 20 then break end end
  return s
end
local function down(l, lim, step)
  local s = 0
  for i = 20, lim, step do s = s + (l[i] or 0) if i <= 1 then break end end
  return s
end
-- (read just before the loop: a float in the slot of the count)
local function field(l) local s = 0 for i = 1, math.huge do s = s + l[i] if i == 20 then break end end return s end
local function const(l) local s = 0 for i = 1, 1e300 do s = s + l[i] if i == 20 then break end end return s end
local function minus(l) local s = 0 for i = 20, -1e300, -1 do s = s + l[i] if i == 1 then break end end return s end
-- (each turn counts near the ends of the integers)
local function edge(init, lim, step)
  local n, last = 0, 0
  for i = init, lim, step do n = n + 1 last = last ~ i if n > 9 then break end end
  return n, last
end

local l = {}
for i = 1, 30 do l[i] = i end
local s = 0
for i = 1, 300 do s = s + field(l) + const(l) + minus(l) end
print(s)

local limits = {huge, -huge, 0/0, 2^63, -2^63, 2^63 - 1024, -2^63 - 2048, 2^53 + 2, 7.5, -7.5, 30, M, m, 0.0}
for j = 1, #limits do
  local s, n = 0, 0
  for k = 1, 200 do
    local lim = limits[k % 97 == 0 and k % #limits + 1 or j]
    s = s + up(l, lim, 1) + down(l, lim, -1) * 3 + up(l, lim, k % 3 + 1) * 5
    local n1, x1 = edge(M - 5, lim, 2)
    local n2, x2 = edge(m + 5, lim, -2)
    local n3, x3 = edge(M - 2000, lim, 1 << 61)
    local n4, x4 = edge(1, lim, 1 << 60)
    local n5, x5 = edge(M - 1030, lim, 512)
    n = n * 3 + n1 + n2 * 11 + n3 * 121 + n4 * 1331 + n5 * 14641 + (x1 ~ x2 ~ x3 ~ x4 ~ x5)
  end
  print(j, s, n)
end
