-- table.insert, remove and move of overlapping items that go in several blocks ('slide'):
-- lengths around those blocks, for values and for tags
local insert, remove, move = table.insert, table.remove, table.move
local function sum (t)
  local h = #t
  for i = 1, #t do
    local v = t[i]
    h = (h * 31 + (v == true and 1 or v == false and 2 or #tostring(v) * 7 + (tonumber(v) or 3) // 1 | 0)) % 1000000007
  end
  return h
end
for _, n in ipairs{1, 2, 127, 128, 129, 255, 256, 257, 1023, 1024, 1025, 1026, 2049, 3000, 5000} do
  local t = {}
  for i = 1, n do t[i] = i % 7 == 0 and "s" .. i or i % 5 == 0 and i / 2 or i % 11 == 0 and (i % 2 == 0) or i end
  local r = {}
  for _, at in ipairs{1, 2, n // 2 + 1, n, n + 1} do
    insert(t, at, -at) insert(t, at, true)
    r[#r + 1] = sum(t)
    r[#r + 1] = tostring(remove(t, at))
    r[#r + 1] = sum(t)
  end
  for _, d in ipairs{1, 2, 7, 31, 33} do
    move(t, 1, n, d + 1) r[#r + 1] = sum(t)
    move(t, d + 1, n + d, 1) r[#r + 1] = sum(t)
  end
  print(n, table.concat(r, " "))
end
