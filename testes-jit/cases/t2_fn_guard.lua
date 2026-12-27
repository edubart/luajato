-- an upvalue of an upvalue of a closure that is not made (ljit_v_fn.c) is only read where
-- that function was seen: others that come into the loop have no upvalues at all
local function mk (a) return function () return function () return a end end end
local function run (h, flag)
  local s = 0
  for i = 1, 100 do
    if flag then local c = h(); s = s + c() end
  end
  return s
end
local h, junk = mk(1), {}
for i = 1, 2000 do junk[i] = load("return function() end")() end
for i = 1, 300 do run(h, true) end
for i = 1, 2000 do run(junk[i], false) end
print(run(h, true), run(junk[1], false))
