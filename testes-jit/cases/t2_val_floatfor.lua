-- 'for' loops that count in floats: a start, limit or step of another type, also where a
-- region is made from nothing else; and one in a called function with its slots far up

local function loop (n, a, b, c)
  local s = 0
  for i = 1, n do
    for x = a, b, c do s = s + x end
  end
  return s
end
local other = {{1.5, {}, 1}, {1.5, "x", 1}, {{}, 1.5, 1}, {1.5, 2, "1"}, {1.5, 2, {}},
               {1.5, nil, 1}, {1.5, 2, nil}, {1, 2, 0.0}, {1, 2, 1}}
for k = 1, #other do
  local a, b, c = other[k][1], other[k][2], other[k][3]
  local f, g = load(string.dump(loop)), load(string.dump(loop))
  for i = 1, 40 do f(5, 1.5, 3, 0.5); pcall(g, 5, a, b, c) end
  print(k, select(2, pcall(f, 50, a, b, c)))
  print(k, select(2, pcall(g, 50, a, b, c)))
end

local names = {}
for i = 1, 65 do names[i] = "v" .. i end
names = table.concat(names, ", ")
local far = load(([[
  local function sum (a, b)
    local s, NAMES = 0.0
    for x = a, b, 0.5 do s = s + x end
    return s
  end
  local n = ...
  local s, NAMES = 0.0, 1, 2, 3
  for i = 1, n do s = s + sum(0.5, 2.0 + (i & 1)) end
  return s, v3
]]):gsub("NAMES", names))
for i = 1, 40 do far(10) end
print(far(300))
