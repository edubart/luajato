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
-- a number of either type that is read before a loop and in it, which is compiled again: the
-- older value named the check of the last reader (the check build stopped)
do
local acc = 0
local function H (v) local t = type(v) if t == "number" then acc = (acc * 31 + math.floor(v)) % 1000003 elseif t == "string" then acc = (acc * 33 + #v) % 1000003 elseif t == "nil" then acc = (acc + 5) % 1000003 elseif t == "boolean" then acc = (acc * 2 + (v and 1 or 0)) % 1000003 elseif t == "table" then acc = (acc * 7 + (type(rawget(v, "x")) == "number" and rawget(v, "x") or 3)) % 1000003 else acc = (acc * 3 + 1) % 1000003 end end
local function f1 (o, q, n, k, T1, T2, T3)
  local l1, l2 = 0, nil
  local i = 0 while i < n do i = i + 1
    o.a = T1
    H(o.a.x) H(o.a.y)
    if i % 4 == 0 then
    o[k], o.b = U2, o[2]
    end
    l1, o[2] = o[1], U3
    if type(l1) == 'table' then H(l1.x) H(rawget(l1, 'y')) end
    H(l2)
  end return l1, l2
end
for r = 1, 30 do i = r
  if r % 7 == 3 then T1, T3 = setmetatable({x = 1.5, y = 'y'}, C2), setmetatable({x = 5, w = 1}, C1) end
  local o = {a = setmetatable({x = i, y = i}, C3), b = ("x"):rep(i % 5), c = {i, i + 1, x = 1}, d = {}, i % 3, nil} local q = {a = 1, 's'}
  do local ok, a, b = pcall(f1, o, q, r % 5, 1, T1, T2, T3) H(ok) H(type(a)) if ok then H(a) H(b) else H((tostring(a):gsub('0x%x+', ''))) end end
  if r % 10 == 0 or r < 4 then print(r, acc) end end print(acc)
end
