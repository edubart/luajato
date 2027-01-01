-- An inlined function sets a field of an object that is older than the loop.
local src = [[
local function inc(o, v) o.x = v end
local function inc2(o, v) o.x = o.x + v; if v == 3 then o.y = v end end
local function f(n)
  local o = {x = 1, y = 2}
  local s = 0
  for i = 1, n do s = s + o.x; inc(o, i) end
  return s, o.x
end
local function g(n)
  local o = {x = 1, y = 2}
  local s, i = 0, 0
  while i < n do i = i + 1; s = s + o.x * o.y; for j = 1, 2 do inc2(o, i) end end
  return s, o.x, o.y
end
return f, g]]
local f, g = load(src)()
for i = 1, 400 do f(i%7) g(i%9) end
for i = 0, 9 do print(i, f(i)) print(g(i)) end
