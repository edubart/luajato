-- Checks of loops that fail at each k-th item: counted up and down, by 'ipairs' and 'pairs', long and
-- short, that run again and again.
local O = setmetatable({v = 0.5}, {__add = function (a, b) return type(a) == "table" and a.v + b or a + b.v end})

local function sum (t, n)
  local s = 0
  for _ = 1, n do
    for i = 1, #t do s = s + 1 + t[i] end
  end
  return s
end

local function list (n, k)   -- 'O' at each k-th place
  local t = {}
  for i = 1, n do t[i] = i % k == 0 and O or i end
  return t
end

local rare, often, none = list(1000, 1000), list(1000, 5), list(1000, 1e9)
print(sum(none, 20), sum(rare, 400), sum(none, 20))

local function many (t, n)
  local s = 0
  for _ = 1, n do
    for i = 1, #t do s = s + 1 + t[i] end
  end
  return s
end
print(many(none, 20), many(often, 40), many(none, 20))

-- counted by 'ipairs', and down, and in many short runs of the loop
local function up (t, n)
  local s = 0
  for _ = 1, n do
    for _, v in ipairs(t) do s = s + v end
  end
  return s
end
print(up(none, 20), up(rare, 300), up(often, 40))
local function down (t, n, k)
  local s = 0
  for _ = 1, n do
    for i = #t, 1, k do s = s + t[i] end
  end
  return s
end
print(down(none, 20, -1), down(rare, 300, -1), down(rare, 300, -3), down(often, 40, -1))
local short = {1, 2, 3, O, 5}
print(down(short, 9000, -1), up(short, 9000), sum(short, 9000))
-- (the keys of 'pairs' count nothing)
local keyed = {}
for i = 1, 300 do keyed[i * 97 % 1009] = i % 6 == 0 and O or i end
local function each (t, n)
  local s = 0
  for _ = 1, n do
    for _, v in pairs(t) do s = s + v end
  end
  return s
end
print(each(none, 20), each(keyed, 300))
