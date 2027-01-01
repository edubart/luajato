-- A method of a string beside an upvalue whose type changes, and a store by a key that varies:
-- the metatable of strings is known, and its nodes are no upvalue (the check build)
local w = 1
-- force seed 90013
local function f(a, b, c, n, key, str)
  local p = 0
  for i = 1, n do
    p = p + str:byte(1)
    w = b[i % 3 + 1]
    a.z, c[key] = c[2], a[key]
  end
  return p, w
end
for r = 1, 400 do
  local a = {x = 1, y = 2, z = 3}
  local p, v = f(a, {1, 2.5, "s"}, {3, 2, 1, x = 2}, r % 7 + 1, r % 5 == 0 and 2 or "x", "z")
  if r % 80 < 7 then print(p, v, a.z) end
end
