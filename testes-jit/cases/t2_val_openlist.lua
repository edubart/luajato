-- tier 2: {...} and {f(x)} in inlined functions and loops: as many items as there are values,
-- nil among them, none, more than a region takes; tables that are made and that are not
local function show (t)  -- its keys in their order
  local s = {}
  for k, v in next, t do s[#s + 1] = tostring(k) .. '=' .. tostring(v) end
  return table.concat(s, ' ')
end
local function list (...) return {...} end
local function after (...) return {'x', ...} end
local function named (...) return {n = select('#', ...), ...} end
local function two (i) return i, i + 1 end
local function some (i)
  if i % 5 == 1 then return end
  if i % 5 == 2 then return i, nil, 'c' end
  if i % 5 == 3 then return nil end
  return i, 2.5
end
local function many (i) return i, 2, 3, 4, 5, 6, 7, 8, 9, 10 end

local kept, s = {}, 0
for i = 1, 400 do
  local p = {two(i)}          -- not made
  s = s + p[1] * p[2]
  p = list(i, 'a', nil)
  s = s + p[1] + (p[3] and 1 or 0)
  p = after(two(i))
  s = s + p[2] + p[3]
  local q = {some(i)}
  local l = {many(i)}
  s = s + #l + l[10]
  q[4] = i; q.name = l; q[3] = true   -- (places in the array and in the hash)
  p[4] = q; p.of = i
  kept[i % 7] = {q, p, list(), list(nil), named(some(i)), l, {some(i)}, after()}
end
print(s)
for i = 0, 6 do
  local k = kept[i]
  k[1].name = #k[1].name; k[2][4] = #k[2]
  for j = 1, 8 do print(i, j, show(k[j])) end
end

-- left in the middle, by an error and a hook
local function bad (i) return i, i > 250 and error('late') or 0 end
print(pcall(function ()
  for i = 1, 300 do s = s + #{bad(i)} end
end), s)
local seen = 0
debug.sethook(function () seen = seen + 1 end, '', 1000)
for i = 1, 2000 do local t = {two(i)}; s = s + t[2] end
debug.sethook()
print(s, seen > 0)

-- varying lengths at one place, with a collection now and then
local function sum (...)
  local s = 0
  for _, v in ipairs{...} do s = s + v end
  return s
end
for i = 1, 600 do
  s = s + (i % 3 == 0 and sum(i, 2) or i % 3 == 1 and sum(i, 2, 3) or sum())
  if i % 200 == 0 then collectgarbage() end
end
print(s)

-- items come before names, also behind nils
local function third (i) return nil, nil, i end
local names, order = {'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'}, {}
for i = 1, 400 do
  local t = {third(i)}
  t[names[i % 8 + 1]] = 0
  order[i % 8 + 1] = t
end
for i = 1, 8 do print(show(order[i])) end
