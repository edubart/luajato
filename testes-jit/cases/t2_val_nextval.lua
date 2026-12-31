-- The next value of a variable of a loop, with a constant added, in sums and differences of the
-- same turn; also where they wrap around.
local function up (m, k)
  local a, b, c, d = k, 0, 0, 0
  for i = 1, m do
    a = a + 1  b = b + a  c = c - b  d = a - d
    if i == 61 then a = a - 3 b = a + b end
  end
  return a, b, c, d
end
local function down (n, t)
  local i, j, s = n, 0, 0
  while i > 0 do
    i = i - 1  j = j + 2
    s = s + (t[i + j] or 1) + (j - i) + (i - j) * 3
    if j - i == n then s = s + i + j end
  end
  return i, j, s
end
local function nested (n)
  local a, s = 0, 0
  for i = 1, n do
    a = a + 7
    for j = 1, 3 do s = s + a; s = s + 5; a = a + s; a = s - a end
    s = s + a
  end
  return a, s
end
local t = {}
for i = 1, 90 do t[i] = i * i end
for r = 1, 60 do
  local a, b, c, d = up(r + 40, r % 2 == 0 and math.maxinteger - 30 or r)
  local i, j, s = down(r + 20, t)
  if r % 6 < 2 then print(a, b, c, d, i, j, s, nested(r)) end
end
