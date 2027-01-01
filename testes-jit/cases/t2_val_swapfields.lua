-- Fields of any type change places in each turn, and the region is left at the end of a turn for
-- a collection that is due: each field has its own value.
local src = [[
local function f(n, x, y)
  local o = {a=x, b=y}
  local i = 0
  while i < n do
    i = i + 1
    o = {a=o.b, b=o.a}
  end
  return o.a, o.b
end
local function g(n, t)
  local o = {a=t[1], b=t[2], c=t[3]}
  local i = 0
  while i < n do
    i = i + 1
    o = {a=o.b, b=o.c, c=t[i % #t + 1]}
  end
  return o.a, o.b, o.c
end
local function h(n, t)
  local p, q = {a=t[1]}, {a=t[2]}
  for i = 1, n do
    p, q = {a=q.a}, {a=p.a}
  end
  return p.a, q.a
end
return f, g, h]]
local f, g, h = load(src)()
local v = {1, "s", 2.5, true, false}
for i = 1, 400 do f(3+i%3, v[i%5+1], v[i%3+1]) g(5, v) h(5, {v[i%5+1], v[i%3+1]}) end
for i = 1, 20 do
  print(i, f(20000+i, v[i%5+1], v[i%3+1]))
  print(i, g(20000+i, v))
  print(i, h(20000+i, {v[i%5+1], v[i%3+1]}))
end
