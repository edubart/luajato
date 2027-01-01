-- An inlined function whose loop begins at the same instruction as the loop around its call:
-- that one is open there, not the function's own
local function inner (n)
  local i, s = 0, 0
  while i < n do i = i + 1; s = s + i end
  return s
end
local function outer (n)
  local i, s = 0, 0
  while i < n do i = i + 1; s = s + inner(i % 5) end
  return s
end
local function first (t, x)
  local i = 1
  repeat if t[i] == x then return i end; i = i + 1 until i > #t
  return 0
end
local function all (t, n)
  local i, s = 1, 0
  repeat s = s + first(t, i % 7); i = i + 1 until i > n
  return s
end
for _ = 1, 5 do print(outer(200), all({3, 1, 4, 5, 2}, 200)) end
