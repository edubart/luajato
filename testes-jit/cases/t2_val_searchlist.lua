-- A loop over 'ipairs' counts its items ahead only up to a multiple of 4096: a search that
-- ends early in a long list took a time that grew with the list.  Lists that end just
-- there, or go on in the hash part, by '__index' or since the loop made them longer
-- The count reads tags 32, then 8 at a time: lists that end at each place
-- decide: entries 5266;
local function sum (t)
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  return s
end
local function count (t)
  local n = 0
  for _ in ipairs(t) do n = n + 1 end
  return n
end
local function find (t, x)
  for i, v in ipairs(t) do if v == x then return i end end
end
local function grow (t, n)
  local s = 0
  for i, v in ipairs(t) do
    s = s + v
    if i < n then t[i + 1] = i + 1 end
  end
  return s
end
local function types (t)  -- the item before a change of type, and its place
  local p, last = 0
  for i, v in ipairs(t) do if v == true then p = p + i end; last = v end
  return p, last
end
local function list (n)
  local t = {}
  for i = 1, n do t[i] = i end
  return t
end
local class = {__index = {}}
for i = 1, 200 do sum{1, 2, 3}; count{1, 2, 3}; find({1, 2, 3}, 3); grow({1}, 3); types{true, false} end
for _, n in ipairs{4095, 4096, 4097, 8191, 8192, 8193, 20000} do
  local t = list(n)
  print(n, sum(t), count(t), find(t, 4096), find(t, 4097), find(t, 5), find(t, -1))
  local h = table.move(t, 1, 4096, 1, {})
  h[4098] = 1; print(sum(h), count(h)); h[4097] = 7; print(sum(h), count(h))
  local o = setmetatable(list(n), class)
  print(sum(o), find(o, n))
  class.__index[n + 1] = 5; print(sum(o), count(o)); class.__index[n + 1] = nil
  print(grow({1}, n))
  local b = {}
  for i = 1, n do b[i] = i % 3 == 0 end
  print(types(b)); b[4097] = "x"; print(types(b))
  print(select(2, pcall(function () for i, v in ipairs(t) do if i == 4100 then error(v) end end end)))
end
local long, s = list(100000), 0
for i = 1, 3 do s = s + sum(long) + count(long) end
for i = 1, 2000 do s = s + find(long, i % 7 + 1) end
print(s)
local function ends (t)
  local n = 0
  for i in ipairs(t) do n = n + i end
  return n
end
local e = 0
for i = 1, 200 do e = e + ends(long) end
for n = 100, 1, -1 do
  local t = list(100)
  t[n] = nil; e = e * 3 % 1000003 + ends(t)
end
print(e)
