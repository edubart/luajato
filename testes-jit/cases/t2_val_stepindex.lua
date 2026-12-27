-- A loop with a variable step has its index as an integer also where checks of it failed:
-- as a value of any type it had the next turn's at the exit from this one, and a turn was
-- left out.  Only checks that fail on purpose lead there, by a seed that shows it:
-- force seed 315
local a = {}
for i = 1, 20 do a[i] = i end
local src = [[local a = ... return function (from, to, step)
  local s = 0
  for n = 1, 12 do
    for i = from, to, step do
      if i % 2 == 0 then s = s + a[i] else s = s + i end
    end
    if s > 1000 then s = s - 1000 end
  end
  return s
end]]
for k = 1, 40 do  -- (a function each, on other lines: other checks fail)
  local f = load(("\n"):rep(k) .. src)(a)
  local r = {}
  for j = 1, 12 do r[j] = f(1 + j % 3, 12 + j % 4, 1 + j % 2) end
  print(k, table.concat(r, " "))
end
