-- An object given away in few turns: a short loop leaves the region there and makes no table in the
-- others; a long one makes it in each turn.  (t2_val_rareaway has the rest)
-- threshold: 200
-- decide: compiled 2, rejected 0; entries 227; deopts 224
local kept = {}
local function loop (n, m)
  local s = 0
  for i = 1, n do
    local p = {x = i}
    if i % m == 0 then kept[i % 7] = p end
    s = s + p.x
  end
  return s
end
local function long (n, m)
  local s = 0
  for i = 1, n do
    local p = {x = i}
    s = s + (i ~ 1) - (s & 1) s = s + (i ~ 2) - (s & 2) s = s + (i ~ 3) - (s & 3)
    s = s + (i ~ 4) - (s & 4) s = s + (i ~ 5) - (s & 5) s = s + (i ~ 6) - (s & 6)
    s = s + (i ~ 7) - (s & 7) s = s + (i ~ 8) - (s & 8) s = s + (i ~ 9) - (s & 9)
    s = s + (i ~ 10) - (s & 10) s = s + (i ~ 11) - (s & 11) s = s + (i ~ 12) - (s & 12)
    s = s + (i ~ 13) - (s & 13) s = s + (i ~ 14) - (s & 14) s = s + (i ~ 15) - (s & 15)
    if i % m == 0 then kept[i % 7] = p end
    s = s + p.x
  end
  return s
end
print(loop(20000, 100), long(20000, 100))
