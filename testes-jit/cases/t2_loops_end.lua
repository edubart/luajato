-- decide: rejected 1; entries 204;
-- a 'while' at the end of another one leaves to where that begins: the region of the outer loop
-- is made and entered there
local function digits (n)
  local s, i = 0, 0
  while i < n do
    i = i + 1
    local x = i
    while x > 0 do s = s + x % 10; x = x // 10 end
  end
  return s
end
print(digits(5000))

-- three of them, and one that ends in a way that does not come to the end of its turn
local function three (n)
  local s, i = 0, 0
  while i < n do
    i = i + 1
    local j = 0
    while j < 3 do
      j = j + 1
      if (i + j) % 5 == 0 then
        s = s + 1
      else
        local k = j
        while k > 0 do k = k - 1; s = s + k end
      end
    end
  end
  return s
end
print(three(3000))

-- a jump back out of a loop, to before the region of that loop
local function out (n, t)
  local s, i = 0, 0
  ::top::
  i = i + 1
  for k, v in next, t do
    s = s + v
    if i < n then goto top end
  end
  for i, v in ipairs(t) do
    s = s + v
    if s % 7 == 3 then n = n + 1; goto top end
  end
  return s, i, n
end
for i = 1, 60 do out(i, {5, 6}) end
print(out(300, {5, 6}))
