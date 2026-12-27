-- Values that are older than a loop and what the region knows of them there.  A field that is
-- carried through a loop of floats, but the region itself stored an integer there before
local function carry (t, n, d)
  local s = 0
  for j = 1, 3 do
    t.x = j; for i = 1, n do t.x = t.x + d end; s = s + t.x
    t.x = j + 0.5; for i = 1, n do t.x = t.x + d end; s = s + t.x
  end
  return s
end
local t = { x = 1 }
for r = 1, 200 do
  local a = carry(t, r % 9, r % 4 == 0 and 0.5 or r % 7 == 0 and 2.25 or 1)
  if r % 20 < 3 then print(r, a, math.type(a)) end
end
-- a new table that gets its metatable in a loop, which is compiled more than once
local mt = { __index = { k = 5, z = 7 } }
local function meta (n, u)
  local t, s = { a = 1 }, 0
  u.t = t
  for i = 1, n do
    u.q = s
    setmetatable(t, mt)
    s = s + (t.k or 0)
    u.w = i
  end
  return s
end
local u = { 1 }
for i = 1, 600 do local a = meta(i > 400 and 1 or i % 3, u); if i % 37 == 0 then print(i, a) end end
-- an instruction done as in tier 1 that takes open values, before such a loop: it names no
-- value but a slot, which may be a higher number than that of any value
do
  local P = {}
  for i = 1, 50 do P[i] = "p" .. i end
  local f = load([[local sink, multi = ... return function (]] .. table.concat(P, ",") .. [[)
    sink(multi())
    local s = 0
    for i = 1, p1 do p2.x = s; s = s + (p2.y or 0); p2.y = i * 0.5 end
    return s
  end]])(function (...) return select("#", ...) end, function () return 1, 2, 3 end)
  local a = 0
  for r = 1, 300 do a = a + f(r % 5, { x = 1 }) end
  print(a)
end
