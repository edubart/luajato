-- a loop with a pcall whose function calls pcall, too: the inner function raises an error,
-- so it is not inlined.  The loop is compiled all the same, with the outer call as in tier 1
-- threshold: 20
-- decide: rejected 0
local function inner (x) if x % 5 == 0 then error(x) end return x end
local function outer (x) local ok, e = pcall(inner, x); return ok and e or e * 2 end
local function loop (n)
  local s = 0
  for i = 1, n do
    local ok, v = pcall(outer, i)
    s = s + v
  end
  return s
end
for _ = 1, 60 do loop(10) end
print(loop(1000), loop(7))
