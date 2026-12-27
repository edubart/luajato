-- tier 2: the iterator of 'ipairs' called by the program: items of one type and of several, the
-- end of the list, lists with a metatable, that change, and arguments that are none
local gen = ipairs{}
local function pass (f, i, ...)
  if i == nil then return nil end
  return i, f(...)
end
local function each (f, gen, t, i)
  repeat i = pass(f, gen(t, i)) until i == nil
end
local function sum (gen, t, i)
  local s, v = 0
  while true do
    i, v = gen(t, i)
    if i == nil then return s, v end
    s = s + v
  end
end
local n = 0
local function add (x) n = n + (tonumber(x) or 1) end
local function count (...) return select('#', ...) end

local ints, mixed, none, words = {}, {}, {}, {}
for i = 1, 40 do
  ints[i] = i; words[i] = 'w' .. i
  mixed[i] = i % 4 == 0 and 'x' or i % 4 == 1 and {} or i % 4 == 2 and i + 0.5 or i
end
local class = setmetatable({5, 6}, {__index = function (t, i) return i < 60 and i or nil end})
for i = 1, 100 do
  each(add, gen, ints, 0); each(add, gen, words, i % 40); each(add, gen, none, 0)
  if i > 50 then each(add, gen, mixed, 0) end
  if i > 80 then each(add, gen, class, 0) end
  n = n + sum(gen, ints, 3) + sum(gen, class, 0)
end
print(n, sum(gen, ints, 0))
for i = 1, 300 do
  n = n + count(gen(ints, i % 50)) + #{gen(ints, i % 50)}   -- (two, or one nil)
  local a, b, c = gen(words, i % 50)
  n = n + (a or 0) + (b and 1 or 0) + (c and 100 or 0)
  n = n + (gen(ints, -i) and 1 or 0)
end
print(n)
print(count(gen(ints, 39)), count(gen(ints, 40)), gen(ints, 40))
print(gen(ints, math.mininteger), gen(ints, math.maxinteger))

local list = {}
for i = 1, 200 do
  local j, v = gen(list, #list)
  assert(j == nil and v == nil)
  list[#list + 1] = i
  j, v = gen(list, #list - 1)
  n = n + j * v
end
print(n)
for i = 1, 200 do list[i] = i % 2 == 0 and i or i + 0.5 end
print(sum(gen, list, 0)); list[100] = nil; print(sum(gen, list, 0)); list[100] = 7.0
print(sum(gen, list, 0))
print(pcall(sum, gen, nil, 0)); print(pcall(sum, gen, ints, 'x')); print(pcall(sum, gen, ints))
print(pcall(sum, gen, ints, 1.0)); print(pcall(sum, gen, ints, '2')); print(pcall(sum, gen, words, 0))
print(sum(gen, {1, 2, 3}, 0), sum(gen, 'str', 0))
