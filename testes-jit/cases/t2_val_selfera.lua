-- a function that is inlined into itself: an instruction in its first loop stays in tier 1
-- (a closure), so that this loop goes by the slots.  The same loop of the inlined copy lies
-- in the second loop, whose values are in registers: it must not go by the slots, too.
-- (It is compiled so only in a call where 'b' is true: hence several counts before)
local text = [[
  local f
  local c = 0
  function f (b, x)
    while b do b = function () end b = false end
    local y = x
    if x then
      for i = 1, 3 do
        x = y
        f()
        c = c + x
        x = 100
        f()
      end
    end
  end
  for w = 1, ... do f(true, nil) end
  for k = 1, 500 do f(true, k) end
  return c
]]
for w = 0, 9 do print(w, load(text)(w)) end
