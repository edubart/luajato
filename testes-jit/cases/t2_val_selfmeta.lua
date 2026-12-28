-- a small metamethod that uses its own operator is inlined into itself.  An instruction in
-- its loop that stays in tier 1 (a closure) makes the loops of both copies go by the
-- slots, where the swap at the end of a turn must not hit what is still read from there
local mt = {}
mt.__add = function (o, again)
  local x, y = o, o[1]
  local q, r, s
  if again == true then x = o + 1 end
  for i = 1, 2 do
    if not again then q = function () end end
    x, y = y, x
    q = x[1]; r = q[1]; s = x[2]
  end
  return x
end
local p = {id = "p"}
local o = setmetatable({p, p, id = "o"}, mt)
p[1] = o; p[2] = o
local n = 0
for i = 1, 3000 do
  local v = o + true
  if v.id == "o" then n = n + 1 end
end
print(n)
