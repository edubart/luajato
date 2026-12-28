-- a result that may be nil (tonumber, string.match, find, next), copies of it, and a loop that
-- begins at one of the copies or at the test itself: the way to the test opens the loop
local function number (s, n)
  local c, i = 0, 0
  while i < n do
    i = i + 1
    local k = 0
    local a = tonumber(s[i % 4 + 1])
    local x = a
    repeat
      local y = a
      if y then c = c + 1 else c = c + 1000 end
      k = k + 1
      a = nil
    until k > 3
  end
  return c
end

local function match (s, n)
  local c, i = 0, 0
  repeat
    i = i + 1
    local k = 0
    local a = s[i % 4 + 1]:match("%d")
    local x = a
    repeat
      local y = a
      if y then c = c + 1 else c = c + 1000 end
      k = k + 1
      a = nil
    until k > 3
  until i >= n
  return c
end

-- (the loop begins at the test)
local function find (s, n)
  local c, i = 0, 0
  while i < n do
    i = i + 1
    local k = 0
    local a = s[i % 4 + 1]:find("%d")
    local x = a
    while a do c = c + a; k = k + 1; if k > 2 then a = nil end end
    c = c + (x or 100)
  end
  return c
end

local function first (s, n)
  local c, i = 0, 0
  while i < n do
    i = i + 1
    local k = 0
    local a = next(s[i % 4 + 1])
    local x, z = a, a
    repeat
      local y = a
      if y then c = c + y else c = c + 1000 end
      k = k + 1
      a = nil
    until k > 3
    c = c + (z or 7)
  end
  return c
end

local s = {"10", "x", "5", ""}
local t = {{1}, {}, {2, 3}, {}}
for r = 1, 6 do
  print(number(s, 1000), match(s, 1000), find(s, 1000), first(t, 1000))
end
