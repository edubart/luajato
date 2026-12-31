-- fields that are looked up wherever they are, with keys that are no short strings: a constant
-- long string and functions; the tables have many layouts, or a class
local long <const> = "a name of more than forty characters, a long string"
local function key (i) return i & 1 end
local tables = {}
for i = 1, 40 do
  local t = {["k" .. i] = i, [key] = i, [math.abs] = 2 * i, [long] = 3 * i, x = 4 * i}
  for j = 1, i % 5 do t["f" .. i * j] = j end
  tables[i] = i % 2 == 0 and t or setmetatable({}, {__index = t})
end
local function same (n, t)  -- (one table all the time)
  local s, abs = 0, math.abs
  for i = 1, n do s = s + key(i) + abs(i) + t[key] + t[abs] + t[long] + t.x end
  return s
end
local function set (n, t)  -- (they change in the loop)
  local s = 0
  for i = 1, n do
    s = s + key(i) + t[key] + t[long] + t.x
    if i % 50 == 0 then t[key] = i; t[("%s"):format(long)] = i; t.x = -i end
  end
  return s
end
local s = 0
for k = 1, 3 do
  for i = 1, 40 do s = s + same(20, tables[i]) end
end
print(s, same(300, tables[1]), same(300, tables[2]))
for i = 1, 40 do s = s + set(120, tables[i]) end
print(s, tables[3][key], tables[4][long])
