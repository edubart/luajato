-- A check of a counted loop that fails only once in many turns gets no version of its own: what
-- helps that turn would slow all others down.
-- threshold: 200
-- decide: compiled 10,
local O = setmetatable({v = 0.5}, {__add = function (a, b) return a + b.v end})
local t = {}
for i = 1, 1000 do t[i] = i end
local function sum ()
  local s = 0
  for i = 1, #t do s = s + 1 + t[i] end
  return s
end
for _ = 1, 20 do sum() end
t[500] = O
local s = 0
for _ = 1, 400 do s = s + sum() end
print(s)
