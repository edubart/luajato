-- decide: rejected 0; entries 28;
-- a check that fails for a float, but met an integer, teaches all reads of the same list and
-- all fields of the same name: versions of these loops do not learn each of them alone
local function list (p, n)
  local s = 0
  for i = 1, n do s = s + p[1] * p[2] - p[3] * i + p[i % 4 + 1]; p[2] = p[4] end
  return s
end
local function dot (a, b, n)
  local s = 0
  for _ = 1, n do s = s + a.x * b.x + a.y * b.y; a.y = b.x; b.y = a.x end
  return s
end
local function show (v) return math.type(v) .. " " .. string.format("%.14g", v) end
local lists = {{1, 2.5, 3, 4.5}, {1.5, 2.5, 3.5, 4.5}, {0.5, 2, 3.5, 4}, {1, 2, 3, 4}}
for k = 1, 60 do
  local p = lists[k % 4 + 1]
  local r = list(p, 40)
  if k > 56 then print(show(r), show(p[2])) end
end
local vs = {{x = 1, y = 2}, {x = 0.5, y = 2}, {x = 3, y = 1.5}, {x = 2.5, y = 0.25}}
for k = 1, 120 do
  local a, b = vs[k % 4 + 1], vs[k % 3 + 1]
  local r = dot(a, b, 30)
  if k > 110 then print(show(r), show(a.y), show(b.y)) end
end
print(pcall(list, {1, 2, "x", 4}, 3))
print(pcall(dot, vs[1], {x = 1, y = {}}, 3))
