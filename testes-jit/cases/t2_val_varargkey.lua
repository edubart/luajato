-- decide: rejected 0;
-- The number of extra arguments is what a vararg parameter has at "n", not at a key that only
-- begins like that: "n\0x"
local function f (n, ...t)
  local s, last = 0, nil
  for i = 1, n do s = s + t.n; last = t["n\0x"] end
  return s, last, t["n\0"]
end
local function g (k, ...t) return t[k] end

local s, x = 0, 0
for i = 1, 300 do  -- (inlined, with a key that is known)
  local a = g("n\0", i, 7)
  s = s + g("n", i, 7)
  if a ~= nil then x = x + 1 end
end
print(s, x)
for i = 1, 300 do f(3, i, i) end
print(f(3, 5, 6))

-- the same with keys that are not known, and names of other keys
local function h (n, k, ...t)
  local s = 0
  for i = 1, n do s = s + (t[k] or 100) end
  return s
end
local function names (n, ...t)
  local s = 0
  for i = 1, n do s = s + (t.n or 0) + (t.x or 1) + (t.name or 10) end
  return s
end
local function sel (n, k, ...)
  local s = 0
  for i = 1, n do s = s + select(k, ...) end
  return s
end
for i = 1, 300 do h(3, "n", i, i); names(3, i, i); sel(3, "#", i, i) end
print(h(3, "n", 5, 6), h(3, "x", 5, 6), h(3, 2, 5, 6), names(3, 5), sel(3, "#", 5, 6, 7), sel(3, 2, 5, 6))
