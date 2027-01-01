-- A function that is returned holds the index of a loop with constant bounds.
local src = [[
local function mk(x) return function(a) return x * 100 + a end end
local function f(m)
  local g
  for i = 1, 3 do g = mk(i) end
  return g(m)
end
local function f2(m)
  local g, s = nil, 0
  for i = 1, 7, 2 do s = s + i * m; g = mk(i) end
  return g(m), s
end
local function f3(m)
  local g, k, s = nil, nil, 0
  for i = 10, 1, -3 do s = s + i * m; g = mk(i + 2); k = mk(s) end
  return g(m), s, k(m)
end
local function f4(m)
  local g, s, r = nil, 0, 0
  for j = 1, 2 do
    for i = 1, 3 do s = s + i * m; g = mk(i) end
    r = r * 1000 + g(j)
  end
  return r, s
end
local function f5(m, st)
  local g, s = nil, 0
  for i = 1, 3 do s = s + i * m; g = mk(i) end
  s = s + 1
  if m == 77 then return pcall(g, {}) end
  return g(m), s
end
return f, f2, f3, f4, f5]]
for _, strip in ipairs{true, false} do
  for k = 1, 5 do
  local f = select(k, load(string.dump(load(src), strip))())
  for i = 1, 3000 do f(i%5) end
  for i = 1, 5 do print(strip, i, f(i))  end
  print(k, f(77)) print(k, f(2.5))
end end
