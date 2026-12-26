-- train loop
-- a field that starts as an integer and becomes a float in the loop
local function mk() return { v = 0, k = 1 } end
local function go(o, n) for i = 1, n do o.v = o.v + o.k if i == 500 then o.k = 0.5 end end return o.v end
local t = 0
for r = 1, 1000 do t = t + go(mk(), 1000) end
print(t)
