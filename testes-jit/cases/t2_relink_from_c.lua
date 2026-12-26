-- tier 2: a function that was called often, then from C (its probe), then with other types:
-- tier 1 goes to the new version, too, and not on through the old one, whose check fails
-- decide: deopts 50;
local function f (a, n)
  if n == 0 then return a[1] end
  return f(a, n - 1) + a[1]
end

local ints, flts = {1, 2, 3}, {1.5, 2.5, 3.5}
local x = 0
for _ = 1, 1500 do x = x + f(ints, 4) end
for _ = 1, 2 do x = x + coroutine.wrap(f)(ints, 1) end
for _ = 1, 3000 do x = x + f(flts, 4) end
print(x)
