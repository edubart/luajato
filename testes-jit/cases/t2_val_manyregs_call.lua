-- as t2_val_manyregs.lua, for calls: slots of an inlined function lie beyond the 128 that a
-- set has; more parameters, or a larger frame, than regions take
local function list(n, f) local t = {}; for i = 1, n do t[i] = f(i) end return table.concat(t, ", ") end
local function var(p) return function(i) return p .. i end end
-- a caller of 'n' locals and a callee of 'k', which is left when an item is no number
local function make(n, k)
  return load("local function f(x, t, i)\n  local " .. list(k, var"a") .. " = " ..
    list(k, function(i) return i % 3 == 0 and "x > " .. i or i % 3 == 1 and "x + " .. i or "x" end) ..
    "\n  if i % 3 == 0 then a1 = a1 + 1 else a2 = a1 end\n  a2 = a2 + (t[i] or 0)\n" ..
    "  if a3 then a1 = a1 + a" .. k - k % 3 - 2 .. " end\n  return a1 + a2, a3, a" .. k ..
    " end\nreturn function(t, m)\n  local " .. list(n, var"v") .. " = " .. list(n, function(i) return i end) ..
    "\n  local s, c = 0, 0\n  for i = 1, m do\n    local r, b, z = f(i, t, i)\n    s = s + r + v" .. n ..
    "; if b then c = c + 1 end; if not z then c = c + 2 end\n    v1 = v1 + 1\n  end\n  return s, c, v1, v" .. n ..
    "\nend")()
end
local t = {}
for i = 1, 40 do t[i] = i end
for _, n in ipairs{20, 60, 90, 100, 105} do
  for _, k in ipairs{8, 20, 40, 60} do
    local f = make(n, k)
    for _ = 1, 60 do f(t, 40) end
    t[33] = 0.5; print(n, k, f(t, 45))
    t[33] = {}; print(n, k, select("#", pcall(f, t, 45)))
    t[33] = 33; print(n, k, f(t, 40))
  end
end
-- 130 parameters and more arguments than that, or fewer; 200 locals and a call with 52 arguments
local wide = load("return function(" .. list(130, var"p") .. ", ...) return p1 + (p130 or 1) + select('#', ...) end")()
local function few(n) local s = 0; for i = 1, n do s = s + wide(i, 2) end return s end
local big = load("local g = ...; return function(n) local " .. list(190, var"v") .. " = " .. list(190, function(i) return i end) ..
  "\n  for i = 1, n do v1 = v1 + g(" .. list(56, function(i) return "v" .. i end) .. ") end return v1 end")(math.min)
local all = load("local w = ...; return function(n) local s = 0; for i = 1, n do s = s + w(" ..
  list(140, function() return "i" end) .. ") end return s end")(wide)
print(few(60), big(60), all(60))
-- a function that is not made changes the caller's variables, in a loop whose index lies 128
-- slots after one of them; and variables of an inlined function, up to the last that has a bit
local function closure(n, k)
  return load("local function h(n, f)\n  local " .. list(k, var"b") .. " = n; local s = 0\n" ..
    "  for i = 1, n do f(i); s = s + i end\n  return s\nend\nlocal function g(n)\n  local " ..
    list(k, var"c") .. " = n; local x, y, z = 0, 0, 0\n" ..
    "  for i = 1, 3 do n = n + h(n, function(i) x = x + i; y = y + x; z = z + 1 end) end\n" ..
    "  return n + x + y + z\nend\nreturn function(m, n)\n  local x, y, z = 0, 0, 0; local " ..
    list(n, var"v") .. " = m; local s = 0\n  for j = 1, m do\n" ..
    "    s = s + h(n, function(i) x = x + i; y = y + x; z = z + 1 end) + x + y + z\n" ..
    "    s = s + g(3)\n  end\n  return s, x, y, z\nend")()
end
for k = 6, 26 do
  local f = closure(100, k)
  for _ = 1, 60 do f(3, 5) end
  print(k, f(4, 10))
end
