-- a function that calls itself with a new table, inlined only as far as it returns without an
-- effect: where that way makes the table ('t[k]'), the call that is made after all has to
-- give the same one
local function F (t, k, d)
  local x = 1
  if k then x = t[k] end
  if x == nil then return 0 end
  t.n = t.n + 1
  if d > 0 then
    local o = {n = d, a = 1, b = 2}
    local r = F(o, k, d - 1)
    return r * 3 + o.n
  end
  return t.n
end
local function G (t, k, d)
  if t[k] == nil then return 0 end
  t.n = t.n + 1
  if d > 0 then
    local o = {n = d, a = 1, b = 2}
    local r = G(o, k, d - 1)
    return r * 3 + o.n
  end
  return t.n
end
count = 0
-- its arguments, which the way sets anew ('t', 'k'), and more of them than it has parameters,
-- so that its other registers are where they were
local function H (t, k, d)
  if k == "b" then k = "a" t = t[k] end
  if t == nil then return 0 end
  if d > 0 then
    if t == 2 then return 7 end
    local r = H({a = {n = d}, b = k}, "b", d - 1)
    return r + (type(t) == "table" and t.n or 100)
  end
  count = count + 1
  return k == "a" and t.n or 50
end
local function I (t, d)
  local x, y = t.a, t.b
  if x == d then return x end
  if d > 0 then return y + I({a = d + 1, b = y + 1}, d - 1, x, {}, y) end
  count = count + 1
  return y
end
-- one that is made on one of two ways and not used after they meet
local function J (t, k, d)
  local n, x = t.n, 1
  if k then x = t[k] end
  if x == nil then return 0 end
  if d > 0 then return n + J({n = d * n, a = 1, b = 2}, k, d - 1) end
  count = count + 1
  return n
end
local K = {"a", "b", "c", "a", false}
for j = 1, 6 do
  local s, u, v, w, x = 0, 0, 0, 0, 0
  for i = 1, 200 do
    s = s + F({n = 1, a = 2}, K[i % 5 + 1], i % 6)
    u = u + G({n = 1, a = 2}, K[i % 4 + 1], i % 6)
    v = v + H({a = {n = i}}, "b", i % 5)
    w = w + I({a = i % 7, b = i}, i % 5)
    x = x + J({n = i, a = 1}, K[i % 5 + 1], i % 5)
  end
  print(s, u, v, w, x, count)
end
