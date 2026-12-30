-- A field that had integers and floats is loaded before the loop, and then it is an integer that
-- no float can be.  What fails there has to teach an instruction that asks: else the region fails
-- at each start (33,000 instead of 500 failed checks for 200,000 calls)
-- decide: deopts 4;
local function run (o, n, d)
  for i = 1, n do o.n = o.n + d end
  return o.n
end
for i = 1, 20 do run({n = i + 0.5}, 40, i % 2 == 0 and 1 or 0.5) end
for i = 1, 200 do run({n = i % 3 == 0 and i + 0.5 or i}, 40, 1) end
for i = 1, 20 do run({n = i % 2 == 0 and i or i + 0.5}, 40, 1) end
local k
for i = 1, 500 do k = run({n = (1 << 53) + 1}, 40, i % 2) end
print(k, math.type(k), run({n = 0.5}, 40, 1), run({n = 1}, 40, 1))
