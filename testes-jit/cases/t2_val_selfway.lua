-- tier 2: a tail call that found another function first and then, most often, the function by
-- itself: the way of the other one is compiled, too
local count, f, g, h = 0
local function num (x) return math.type(x) and x or 0 end
f = function (n, a, b, c)
  if n <= 0 then return n, a, b, c end
  count = count + 1
  if count > 200000 then return n end  -- (it ran for ever)
  return g(n - 1, 0.5, num(b) + 1, n)
end
local function swap (n, a, b, c) return h(n - 1, num(a) + 1, num(b) + 1, num(c) + 1) end
local function none () end
local function first (n, a, b, c)
  if n <= 0 then return n, a, b, c end
  return h(n - 1, a, b, nil)
end
for i = 1, 60 do h = i % 3 == 1 and none or f end
h = f
local s = 0
for i = 1, 900 do
  g = i % 2 == 1 and f or swap
  local _, _, a, b, c = pcall(first, i % 67, 'x', {v = i}, i % 5 ~= 0 and i + 0.5 or nil)
  s = s + num(a) + num(b) * 2 + num(c)
end
print(count, s)

-- the same with three functions, by turns
local function other (n, a, b, c) return n, c, b, a end
local ways = {f, swap, other}
for k = 1, 3 do
  for i = 1, 90 do
    g = ways[(i // k) % 3 + 1]
    local n, a, b, c = first(i % 13, i, 2, 3)
    s = s + num(n) + num(a) + num(b) * 2 + num(c)
  end
  print(count, s)
end
