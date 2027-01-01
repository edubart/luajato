-- A function whose tail calls of itself are its loop, with two ways back, one with an object of
-- that turn: they meet at its first instruction, which has none before it (the asan build)
local function f(n, s)
  if n <= 0 then return s end
  if n % 2 == 0 then return f(n - 1, {s[1] + 1}) end
  return f(n - 1, s)
end
local g
for k = 1, 2000 do g = f(9, {k}) end
print(g[1])
