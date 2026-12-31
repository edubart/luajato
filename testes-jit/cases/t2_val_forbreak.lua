-- A generic loop at the end of a 'while' that every turn leaves by 'break': that jumps right
-- back to the 'while', so the region ends before the iterator's call (this hung)
local function it (s, i) if i < s then return i + 1, s end end
local function run (n, g, s)
  local z, c, d = 0, 0, 0
  while z < n do
    z = z + 1
    if z % 3 > 0 then
      c = c + 1
      for v in g, s, 0 do d = d + v if v then break end end
    end
  end
  return z, c, d
end
local function two (n, g, s)
  local z, d = 0, 0
  while z < n do
    z = z + 1
    for v, w in g, s, 0 do
      if v > 1 then break end
      if d % 7 == 0 then d = d + w break end
      d = d + 1
    end
  end
  return z, d
end
for _ = 1, 8 do
  print(run(300, it, 5)) print(run(300, it, 0))
  print(two(300, it, 5)) print(two(300, it, 1))
end

-- the same, first in few turns: the way that 'break' leaves is one that the region has no code
-- for ('v:way', t2.val.openway)
do
  local function it (s, i) if i < s then return i + 1, s end end
  local function run (n, g, s)
    local z, c, d = 0, 0, 0
    while z < n do
      z = z + 1
      if z % 3 > 0 then
        c = c + 1
        for v in g, s, 0 do d = d + v if v then break end end
      end
    end
    return z, c, d
  end
  for _ = 1, 3 do run(3, it, 5) end
  for _ = 1, 4 do print(run(300, it, 5)) print(run(300, it, 0)) end
end
