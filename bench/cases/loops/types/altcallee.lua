-- train loop
-- the function called in the loop changes, and what it returns
local function f1(x) return x + 1 end
local function f2(x) return x * 0.5 end
local function run(f, n) local s = 0 for i = 1, n do s = s + f(i) end return s end
local t = 0
for r = 1, 1500 do t = t + run(r % 2 == 0 and f1 or f2, 300) end
print(t)
