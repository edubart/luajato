-- a 'while' at the end of another one leaves to where that begins; there also begins
-- a 'for' ...
local function both (n)
  local s, x = 0, 0
  for i = 1, n do
    while x < i * 10 do
      x = x + 1
      local y = x
      while y > 0 do s = s + y % 10; y = y // 10 end
    end
    x = x - 5
  end
  return s
end
for i = 1, 30 do both(10) end
print(both(300))

-- ... or a loop that never becomes a region, since two in it cross each
-- other; the inner one is compiled again after that is known
local function crossed (n, m)
  local s, i, z = 0, 0, 0
  while i < n do
    i = i + 1
    ::one::
    z = z + 1
    ::two::
    z = z + 2
    if z % 97 == 0 then goto one end
    z = z + 1
    if z % 89 == 0 then goto two end
    local y = i > 2 * m and i + 0.5 or i > m and i or 0
    while y > 0 do s = s + y % 10; y = y // 10 end
  end
  return s, z
end
print(crossed(4000, 1000))
