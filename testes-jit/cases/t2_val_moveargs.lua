-- table.move is the first store of a turn, and what comes after it is a check: a string that a
-- library function makes, which goes before the store with its arguments
local move = table.move
local t = {1, 2, 3, 4, 5, 6, 7, 8}
local function f (n)
  local q
  for i = 1, n do
    local k = i % 3 + 1
    move(t, 1, 3, k)
    q = tostring(k)
  end
  return q
end
for i = 1, 20 do print(f(100 + i), table.concat(t, " ")) end
-- decide: compiled 2, rejected 0
-- decide: deopts 0;
