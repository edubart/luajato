-- decide: rejected 1;
-- Loops whose compiling begins again and again: a limit ends it, and objects that turn
-- out to be tables late are made before the outermost loop at once.

local function rep (n, f, sep)
  local t = {}
  for i = 1, n do t[i] = f:gsub("#", i) end
  return table.concat(t, sep or " ")
end

-- types that go around once per turn: each loop around doubles the times that the
-- innermost one is compiled
local deep = load("local x = ... local a, b, c = 0, 1, 2 " ..
                  rep(18, "for j# = 1, 1 do") .. " a, b, c = b, c, a + x " ..
                  ("end "):rep(18) .. " return a, b, c")

-- each object is found in another one a round later
local chain = {}
for i = 1, 19 do chain[i] = ("p%d.x = p%d"):format(20 - i, 21 - i) end
local linked = load("local x = ... " .. rep(20, "local p# = {x = x, y = #}") ..
                    " local n = 0 " .. rep(4, "for j# = 1, 2 do") .. " " ..
                    table.concat(chain, " ") .. " n = n + p2.y " .. ("end "):rep(4) ..
                    " return n, p1.y, p1.x.x.y")

for i = 1, 60 do
  local a, b, c = deep(0.5)
  if i % 20 == 0 then print(a, b, c) end
end
for i = 1, 60 do
  local n, y, z = linked(i)
  if i % 20 == 0 then print(n, y, z) end
end
