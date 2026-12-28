-- One loop with more names of fields than there are kinds of memory (45): some names share a
-- kind then, and what is stored to one field still has to be seen by its next read
local src = {"local t, u, n = ...\nlocal s = 0\nfor i = 1, n do\n"}
for j = 1, 70 do
  src[#src + 1] = ("  t.f%d = t.f%d + i\n  u.f%d = %d\n  s = s + t.f%d * u.f%d\n"):format(
                   j, j, j % 70 + 1, j, j % 7 + 1, j)
end
src[#src + 1] = "end\nreturn s"
local f = load(table.concat(src))

local function new (k)
  local t = {}
  for j = 1, 70 do t["f" .. j] = j * k end
  return t
end

for r = 1, 4 do
  local t, u = new(r), new(1)
  print(f(t, u, 100), f(t, t, 30), t.f1, t.f45, t.f46, t.f70, u.f70)
end
