-- t[y + i - 2^27], where the last i is -2^27: both constants at the limit give an offset of
-- 2^31 bytes, which is no int any more
local function sum (t, y)
  local s = 0.0
  for i = -134217728 - 9, -134217728 do s = s + t[y + i - 134217728] end
  return s
end
local function fill (t, y)
  for i = -134217728 - 9, -134217728 do t[y + i - 134217728] = 2.25 end
end
local t, r = {}, 0
for i = 1, 20 do t[i] = i + 0.5 end
for k = 1, 5000 do r = r + sum(t, 268435456 + 10 + k % 5) end
print(r)
for k = 1, 5000 do fill(t, 268435456 + 10 + k % 5) end
print(table.concat(t, " "))
