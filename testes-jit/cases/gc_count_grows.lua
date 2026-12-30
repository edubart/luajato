-- A loop that makes tables or closures nobody uses, until the memory in use has grown: a region
-- makes them, or the loop would take a hundred times as many turns.
collectgarbage("stop")
local start
-- (LUA_JIT_FORCE can hide from the compiler what the call asks for)
local most = os.getenv("LUA_JIT_FORCE") and math.huge or 20000

local turns = 0
start = collectgarbage("count")
while collectgarbage("count") - start < 500 do local t = {turns}; turns = turns + 1 end
print(turns < most)

turns, start = 0, collectgarbage("count")
repeat
  local p = {x = turns, y = turns + 1, z = {turns}}
  turns = turns + p.y - p.x
until collectgarbage("count") - start > 500
print(turns < most)

turns, start = 0, collectgarbage("count")
while collectgarbage("count") - start < 500 do
  local function f () return turns end
  turns = f() + 1
end
print(turns < most)

-- (where the call never comes, tables stay unmade as before)
local sum = 0
for i = 1, 3000 do
  local p = {x = i}
  if i < 0 then sum = sum + collectgarbage("count") end
  sum = sum + p.x
end
print(sum)
