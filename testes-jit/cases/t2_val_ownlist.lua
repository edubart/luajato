-- table.insert, remove, move, unpack and sort of lists that have a metatable: in their arrays
-- if it has neither '__len' nor '__newindex' and no item is nil that '__index' would give
local asked, stored = 0, 0
local C = {__index = function (_, k) asked = asked + 1 return k == 3 and "three" or nil end}
local Len = {__len = function (t) return rawlen(t) - 1 end}
local New = {__newindex = function (t, k, v) stored = stored + 1 rawset(t, k, v) end}
local Class = {} Class.__index = Class
function Class.name () return "list" end
local insert, remove, move, unpack, sort = table.insert, table.remove, table.move, table.unpack, table.sort

local function show (t)
  local r = {}
  for i = 1, 9 do r[i] = tostring(rawget(t, i)) end
  return table.concat(r, " ")
end
local function run (f, make, mt)
  local r, a, b
  for i = 1, 150 do  -- the function is called in a region, first with other lists
    local t = setmetatable(make(), i > 100 and mt or Class)
    asked, stored = 0, 0
    r, a, b = pcall(f, t, i > 100 and i or 0)
    if i > 148 or i == 100 or i == 101 then print(show(t), r, a, b, asked, stored) end
  end
end
local lists = {
  function () return {1, 2, 3, 4} end,                 -- full
  function () return {1, 2, nil, 4} end,               -- a hole
  function () return {5, 4, 3, 2, 1, nil, nil} end,    -- room
  function () return {} end,
  function () return {[4] = 1, [3] = 2, [2] = 3, [1] = 4} end,  -- no array
  function () local t = {} t[1] = "a" t[2] = "b" t[3] = "c" t[4] = "d" t[5] = "e" t[3] = nil return t end,
}
local calls = {
  function (t, i) insert(t, 1, i) return #t end,
  function (t, i) insert(t, 2, i) insert(t, 2, i + 0.5) end,
  function (t, i) insert(t, i) insert(t, nil) return #t end,
  function (t) return remove(t, 1), #t end,
  function (t) return remove(t), remove(t) end,
  function (t) return remove(t, #t + 1), remove(t, 2) end,
  function (t) return show(move(t, 1, 4, 2)) end,
  function (t) return show(move(t, 1, 4, 1, setmetatable({}, getmetatable(t)))) end,
  function (t) return show(move({7, 8, 9}, 1, 3, 3, t)) end,
  function (t) return select("#", unpack(t)), (select(2, unpack(t, 1, 3))) end,
  function (t) return unpack(t, 2, 3) end,
  function (t) sort(t) return show(t) end,
  function (t) sort(t, function (a, b) return a > b end) return show(t) end,
}
for c, f in ipairs(calls) do
  for l, make in ipairs(lists) do
    for m, mt in ipairs{Class, C, Len, New} do
      -- (lists in hash parts that get holes have a length that depends on the hash seed)
      if l ~= 5 or m < 3 then io.write(c, " ", l, " ", m, "\n") run(f, make, mt) end
    end
  end
end

-- table.move asks the '__eq' of either table when the places overlap
do
  local n = 0
  local Eq = {__eq = function () n = n + 1 return n % 2 == 0 end}
  local function f (a, b) move(a, 1, 3, 2, b) return b[2] + b[4] end
  local s = 0
  for i = 1, 300 do
    s = s + f({1, 2, 3, 4}, {5, 6, 7, 8})
    if i > 200 then
      s = s + f(setmetatable({1, 2, 3, 4}, Eq), {5, 6, 7, 8}) + f({1, 2, 3, 4}, setmetatable({5, 6, 7, 8}, Eq))
    end
  end
  print(s, n)
end

-- compiling 'return unpack(t)' does not change which end '#' finds in a list with holes
do
  local function f (t) return unpack(t) end
  for i = 1, 60 do
    local t = {1, 2, 3, 4, 5, 6, 7, 8} t[2] = nil t[5] = nil
    local a = #t t[8] = nil local b = #t t[8] = 1 f(t) t[4] = nil f(t) f(t)
    if i > 1 and i < 40 then io.write(a, b, #t, select("#", f(t)), " ") end
  end
  print()
end

-- a class that gets '__len' or '__newindex' while the loop runs
local function late (t, n, mt, ev, fn)
  local s = 0
  for i = 1, n do
    insert(t, 1, i)
    s = s + remove(t, 2) + #t
    if i == n - 50 then mt[ev] = fn end
  end
  return s
end
for ev, fn in pairs{__len = function () return 2 end} do
  local mt = {__index = Class}
  print(late(setmetatable({1, 2, 3}, mt), 300, mt, ev, fn))
end
local mt, n = {}, 0
print(late(setmetatable({1, 2, 3}, mt), 300, mt, "__newindex", function (t, k, v) n = n + 1 rawset(t, k, v) end), n)
