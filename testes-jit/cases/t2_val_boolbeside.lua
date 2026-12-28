-- t[i + c] gets a string, then t[i + d], a boolean, is read: for all c and d of -20 to 20.
-- (The offset of a tag, by which booleans are read, is that of the value of another item:
-- c = -1 and d = 5, 1 and -11, ...)
local bad = {}
for c = -20, 20 do
  for d = -20, 20 do
    local f = load(([[local t, c = ...
      local n = 0
      for i = 21, 185, 41 do
        t[i + %d] = c
        if t[i + %d] then n = n + 1 end
      end
      return n]]):format(c, d))
    local t = {}
    for i = 1, 205 do t[i] = i == 62 + d end  -- (true in the second turn)
    local n = 0
    for _ = 1, 5 do n = n + f(t, "z") end
    if n ~= (c == d and 25 or 5) then bad[#bad + 1] = c .. ":" .. d end
  end
end
print(#bad, table.concat(bad, " "))
