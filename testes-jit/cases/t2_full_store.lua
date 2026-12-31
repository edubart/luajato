-- a store finds no more room in the compiler's table of values: loops of growing length with
-- their stores at the end, and little room
if not arg[1] then
  local p = io.popen("LUA_JIT_MAXVALUES=400 '" .. arg[-1] .. "' '" .. arg[0] .. "' run")
  io.write(p:read("a")); p:close()
  return
end
for n = 20, 150 do
  local s = {"local t, x, y = ...; local a; local z = 0; for i = 1, 40 do"}
  for j = 1, n do s[#s + 1] = ("a = x * %d.5 + i; a = a * y + x; z = z + a"):format(j) end
  s[#s + 1] = "t.f = z; t.g = z end return t.f"
  local f = load(table.concat(s, "\n"))
  local z = f({f = 0.5, g = 0.5}, 2.5, 1e-3)
  if n % 10 == 0 then print(z) end
end
