-- a region that lacks room for its calls at some of its entries only, those from the end of a
-- recursion: it is made after 1000 of them (T2_LACKS), however many other entries there are
-- decide: rejected 0; entries 55776; deopts 4;
local Random = {}
Random.__index = Random
local function band (a, b) return a & b end
function Random:next () self.seed = band(self.seed * 1309 + 13849, 65535); return self.seed end
local sum
local function build (depth, random)
  if depth == 1 then
    local leaf = {n = random:next() % 10 + 1}
    sum = sum + leaf.n
    return leaf
  end
  local arr = {n = 4}
  for i = 1, 4 do arr[i] = build(depth - 1, random) end
  return arr
end
local function above (random, ...)  -- (its arguments move the frames in the stack)
  build(6, random)
  return ...
end
local s, args = 0, {}
for i = 1, 40 do
  sum = 0
  args[i] = i
  coroutine.wrap(above)(setmetatable({seed = 74755}, Random), table.unpack(args))
  s = s + sum
end
print(s)
