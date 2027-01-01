-- thousands of functions that get hot one after the other: from some amount of code on those
-- that get hot by calls are compiled only when they do so again soon, and new ones wait longer.
-- Each of them would be about 6,000 candidates
-- threshold: 64
-- decide: candidates 3

local fs = {}
for i = 1, 1500 do
  fs[i] = load("local a = ...; return a * 2 + " .. i, "=f", "t")
end
local function round (n)
  local s = 0
  for _ = 1, n do
    for i = 1, #fs do s = s + fs[i](i) end
  end
  return s
end
local one = 1500 * 1501 // 2 * 3
for k = 1, 8 do assert(round(100) == 100 * one) end
for i = 1, 20 do  -- now some of them alone
  local s = 0
  for k = 1, 2000 do s = s + fs[i](k) end
  assert(s == 2000 * 2001 + 2000 * i)
end

for r = 1, 3000 do  -- each runs once
  local n = r % 7 * 100 + 50
  local f = load("local t = {}; for i = 1, " .. n .. " do t[i] = i + " .. r .. " end\n" ..
                 "local s = 0; for i = 1, #t do s = s + t[i] end; return s, #t")
  local s, k = f()
  assert(k == n and s == n * (n + 1) // 2 + n * r)
end

print "ok"
