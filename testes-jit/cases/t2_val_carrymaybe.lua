-- An item that was an integer or a float gets a float, and then another store may have put an
-- integer there: the later read takes the newer one.
local src = [[
local function f(n, t, k)
  local s = 0.0
  for i = 1, n do
    local v = t[k]
    s = s + v
    t[k] = v + 0.5
    t[k] = i
  end
  return s, t[k]
end
local function g(n, t, k)
  local s = 0.0
  for i = 1, n do
    local v = t[i]
    s = s * 0.5 + v
    t[i + 1] = v + 0.5
    t[k] = i
  end
  return s, t[k]
end
local function h(n, t, k, j)
  local s = 0.0
  for i = 1, n do
    local v, w = t[k], t[j]
    s = s * 0.5 + v + w * 2
    t[k] = v + 0.5
    t[j] = i
  end
  return s, t[k], t[j]
end
return f, g, h]]
local f, g, h = load(src)()
local function mk(m) local t = {} for i = 1, 12 do t[i] = (i + m) % 2 == 0 and i or i + 0.25 end return t end
for i = 1, 400 do f(10, mk(i), i%3+1); g(10, mk(i), i%3+1) h(10, mk(i), i%3+1, 5) end
for i = 1, 8 do for m = 1, 2 do print(i, m, f(7, mk(m), i)) print(g(i, mk(m), 3)) print(h(i, mk(m), 2, 2)) print(h(i, mk(m), 2, 3)) end end
