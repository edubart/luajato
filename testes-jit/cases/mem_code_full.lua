-- compiled functions stay alive until the 64 MB of code are full, the last page
-- too; what comes then stays in the interpreter
local keep, s = {}, 0
local function add (items, count)
  local t = {}
  for k = 1, items do t[k] = "s = s + (t.x" .. k % 200 .. " or n)" end
  local src = "local n, t = ...; local s = 0; " .. table.concat(t, " ") .. " return s"
  for i = 1, count do
    keep[#keep + 1] = assert(load(src))
    s = s + keep[#keep](i, {x3 = i})
  end
end
add(4000, 4)  -- (over 1 MB of code in one function: arm64 and riscv64 have none)
add(250, 384)
add(16, 64)  -- (what is left between them)
for i = 1, 1500 do
  local f = assert(load("local a = ... ; for i = 1, 2 do a = a + i end return a"))
  s = s + f(i); keep[#keep + 1] = f
end
print(s)
