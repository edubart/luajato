-- the last item of a list finds no name (VNAMES - VFLD of them, 96): that instruction is
-- as in tier 1, and the region goes on
-- decide: rejected 0;
local src = {"local a, b = ...; local s = 0; for x = 1, 300 do\n"}
for i, n in ipairs {8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 3, 3, 3, 8, 2} do
  local t = {}
  for j = 1, n do t[j] = j % 3 == 1 and "b + " .. i + j or "a * " .. j end
  src[#src + 1] = ("local t%d = {%s}\n"):format(i, table.concat(t, ", "))
  src[#src + 1] = ("s = s + t%d[%d] + t%d[1] + #t%d\n"):format(i, n, i, i)
end
src[#src + 1] = "end return s"
local f, r = assert(load(table.concat(src))), 0
for x = 1, 3 do r = r + f(x, x % 7) end
print(r)
