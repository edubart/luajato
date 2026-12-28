-- Loops over 'ipairs' with an instruction that runs as in tier 1: each turn reads its item.
local function tree(n, d) local t = {id = n, kids = {}} if d > 0 then for i = 1, 3 do t.kids[i] = tree(n * 3 + i, d - 1) end end return t end
local function count(n) local c = n.id for _, k in ipairs(n.kids) do c = c + count(k) end return c end
print(count(tree(1, 5)), count(tree(2, 5)))

-- 'f' may do anything with the list
local function walk(t, f, n)
  local s = 0
  for r = 1, n do
    for i, v in ipairs(t) do
      s = s + i
      if type(v) == "number" then s = s + v end
      f(t, i, r, v)
    end
  end
  return s
end
local function none() end
print(walk({1, 2.5, "x", {}, true, false, 7}, none, 30), walk({}, none, 30), walk({1, nil, 3}, none, 30))
print(walk({1, 2, 3}, function(t, i, r) if i == #t and i < 20 and r > 10 then t[i + 1] = i end end, 30))
print(walk({1, 2, 3, 4, 5, 6}, function(t, i, r) if i == 3 and r % 7 == 0 then t[4] = nil else t[4] = r end end, 30))
print(walk({1, 2, 3, 4, 5, 6}, function(t, i, r) if r % 5 == 0 and i == 2 then table.remove(t) end end, 30))
local P = setmetatable({}, {__index = function(_, i) if i <= 5 then return i * 2 end end})
print(walk(P, none, 30), walk(setmetatable({9}, {__index = {8, 7, 6}}), none, 30))
print(walk(setmetatable({}, {__index = P}), none, 30))
print(pcall(walk, 5, none, 3))
print(select(2, pcall(walk, {1, 2, {}, 4}, function(_, i, r) if r == 20 and i == 3 then error("here", 0) end end, 30)))

-- only the index; a way out; the variable is written; a counted loop and another one inside
local function more(t, f, n)
  local s = 0
  for r = 1, n do
    for i in ipairs(t) do s = s + i; f(i) end
    for i, v in ipairs(t) do if v == r then f(i) break end s = s + v end
    for i, v in ipairs(t) do v = v + i; f(v); s = s + v end
    for i, v in ipairs(t) do
      for j = 1, 3 do s = s + j * v end
      for j, w in ipairs(t) do if w ~= v then s = s + j end end
      f(i)
    end
  end
  return s
end
print(more({5, 6, 7, 8}, none, 40))
local closed = {}
for r = 1, 40 do for i, v in ipairs{r, 2, 3} do closed[i] = function() v = v + 1 return v end; none(v) end end
print(closed[1](), closed[1](), closed[2](), closed[3]())

-- in an inlined function, and with a coroutine that stops in the loop
local function each(t, f) for i, v in ipairs(t) do f(v, i) end end
local s = 0
for r = 1, 40 do each({r, 2, "3"}, function(v, i) s = s + v * i end) end
print(s)
local co = coroutine.wrap(function() return walk({1, 2, 3}, function(_, i, r) if (r + i) % 11 == 0 then coroutine.yield(r, i) end end, 30) end)
for i = 1, 8 do io.write(tostring(co()), " ") end print()

-- the iterator itself, or its state, changes while the loop runs
local function swap(at, val)
  return function(_, i, r)
    if r == 25 and i == 2 then
      for k = 1, 50 do
        local name, v = debug.getlocal(2, k)
        if name == nil then break end
        if name == "(for state)" and type(v) == at then debug.setlocal(2, k, val) break end
      end
    end
  end
end
print(walk({1, 2, 3, 4}, swap("function", function(t, i) if i < 9 then return i + 1, 100 end end), 30))
print(walk({1, 2, 3, 4}, swap("function", next), 30))
print(walk({1, 2, 3, 4}, swap("table", {7, 7, 7, 7, 7, 7}), 30))

-- the loop begins as in tier 1, with a variable to be closed
local nclosed = 0
local mt = {__close = function() nclosed = nclosed + 1 end}
local function other(t) return ipairs(t), t, 0, setmetatable({}, mt) end
local function closing(A, n, iter, late)
  local s, i = 0, 0
  while i < n do
    i = i + 1
    for k, v in iter(A) do
      s = s + math.floor(k * 0.5)
      if v == 7 then none() elseif v == 8 and i % 5 == 0 then break end
    end
    if i == 25 then iter = late end
  end
  return s
end
for r = 1, 8 do
  print(pcall(closing, {1, 2, 3, 7, 8, 9}, 30, other, other))
  print(pcall(closing, {1, 2, 3, 7}, 30, ipairs, other), nclosed)
end
