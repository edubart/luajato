-- as t2_val_allturns.lua, where the first table is made in the function, too: a new table is
-- its own example, and as many like it follow as the loop had turns.  Then other lengths
local function base(x, y) return {x = x, y = y} end
local function chain(n, m, x, y, at, mt)
  local p = base(x, y)
  if mt then p = setmetatable({y = y}, mt) end
  for i = 1, n do p = setmetatable({}, {__index = p}); if i == at then p.x = 0.5 end end
  local s = 0
  for i = 1, m do s = s + p.x * i - p.y end
  return s
end
local function plain(n, m)
  local p = base(5, 7)
  for i = 1, n do p = setmetatable({}, {__index = p}) end
  local s = 0
  for i = 1, m do s = s + p.x * i - p.y end
  return s
end
for r = 1, 2 do for _ = 1, 200 do plain(9, 200) end print(plain(9, 3000)) end
for n = 1, 7 do for _ = 1, 100 do plain(n, 50) end print(plain(n, 60)) end
for _, n in ipairs{9, 3, 1, 20} do
  for _ = 1, 200 do chain(n, 200, 5, 7); plain(n, 200) end
  print(n, chain(n, 3000, 5, 7), plain(n, 3000))
  for k = 0, 11 do print(n, k, chain(k, 90, 5, 7), plain(k, 90), chain(n, 90, 5, 7, k)) end
  print(n, chain(n, 90, 1.5, 2), pcall(chain, n, 90, nil, 2), pcall(chain, n, 90, "4", 2))
  print(n, chain(n, 90, 0, 4, 0, {__index = {x = 3}}), chain(n, 90, 0, 4, 0, {__index = function() return 11 end}))
  print(n, chain(n, 90, 5, 7), plain(n, 90))
end
