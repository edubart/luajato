-- The float of the last turn is used after the one for the next turn was made.
local src = [[
local function f(n, x)
  local i, s = 0, 0.5
  while true do
    if i >= n then break end
    i = i + 1
    local y = x * 0.5 + 1
    s = s + x
    x = y
  end
  return s, x, i
end
local function g(n, x)
  local i, s = 0, 1
  while i < n do
    i = i + 1
    local y = x * 3 + 1
    s = s ~ x
    x = y & 0xffffff
  end
  return s, x, i
end
local function h(n, x)
  local i, s = 0, 1
  while i < n do
    i = i + 1
    local y = x - 7
    s = s + (x ~ i) * 3
    x = y
  end
  return s, x, i
end
local function k(n, x, t)
  local i, s = 0, 1
  while i < n do
    i = i + 1
    local y = t[i % #t + 1]
    s = s + x
    t[1] = y + i
    x = y
  end
  return s, x, i
end
return f, g, h, k]]
local f, g, h, k = load(src)()
for i = 1, 50 do f(30, 2.5) g(30, i) h(30, i) k(30, i, {1,2,3}) k(30, i, {1,2,3}) end
for i = 0, 5 do print(f(i, 1.5)) print(g(i, 9)) print(h(i, 9)) print(k(i, 9, {4,5,6})) end
