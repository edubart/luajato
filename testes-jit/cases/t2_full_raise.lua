-- a call that can only raise an error is refused, and what it calls is looked at once more: the
-- compiler's tables may have no more room just for that.  Functions of growing length with such a
-- call at the end, and little room
if not arg[1] then
  local p = io.popen("LUA_JIT_MAXVALUES=400 '" .. arg[-1] .. "' '" .. arg[0] .. "' run")
  io.write(p:read("a")); p:close()
  return
end
for n = 10, 400 do
  local s = {"local g = ... return function(x, t) local s = 1"}
  for j = 1, n do s[#s + 1] = ("s = s ~ (x << %d)"):format(j % 50) end
  s[#s + 1] = "if x > 0 then t(g(1, x, s)) end return s end"
  local f = load(table.concat(s, "\n"))(select)
  local ok, e
  for i = 1, 6 do ok, e = pcall(f, i, {}) end
  if n % 50 == 0 then print(f(0, nil), ok, e) end
end
