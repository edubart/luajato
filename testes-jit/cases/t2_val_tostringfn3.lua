-- a function below 'pcall' or 'tostring' with a call that a region can't do: that of 'pcall' or
-- 'tostring' is as in tier 1 then, and the rest is in the region
-- decide: rejected 0;
local rep = string.rep
local o = setmetatable({}, {__tostring = function (o) if o.y then coroutine.yield(1) end return "y" end})
local function f (x) if x > 2500 then coroutine.yield(x) end return x end
local function run ()
  local s = 0
  for i = 1, 3000 do
    s = s + #tostring(o) + select("#", pcall(f, i))
    local ok, v = pcall(f, i)
    s = s + (ok and v or 0)
    o.y = i == 2990
  end
  return s
end
print(coroutine.wrap(function () return pcall(run) end)())
local co, n = coroutine.wrap(run), 0
while n < 3 do print(co()); n = n + 1 end
print(pcall(run))
