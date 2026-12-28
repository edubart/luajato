-- constant indices so far from an array that their offsets in the compiler's values are as
-- large as the mark of a field (VFIELD); the check build looks for the guards of each read
local function rd (t, n)
  local c = 0
  for i = 1, n do
    if t[1 << 27] == nil then c = c + 1 end
    if t[(1 << 27) - 2] == nil then c = c + 1 end
    if t[-100000000] == nil then c = c + 1 end
    if t[-(1 << 27)] == nil then c = c + 1 end
    if t[i % 3 + 1] then c = c + 1 end
  end
  return c
end
local t = {1, 2, 3}
for w = 1, 200 do rd(t, 10) end
print(rd(t, 100))
t[1 << 27] = 1; t[-100000000] = 2
print(rd(t, 100))
