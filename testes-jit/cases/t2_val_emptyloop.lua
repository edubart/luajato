-- tier 2: a function that is only an endless empty loop, which a hook ends
-- decide: compiled 2, rejected 0;
-- decide: inlined: compiled 2
local n = 0
local function hook () n = n + 1; error("enough", 0) end
local function run (stop)
  debug.sethook(hook, "", 1000)
  local ok, e = pcall(function () while true do end end)
  debug.sethook()
  return ok, e
end
for i = 1, 60 do run() end
print(run())
print(n)
