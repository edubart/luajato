-- An upvalue that changes its type inside a loop, in one of its turns.
local src = [[
local u, log = 1, ...
local function f(n, at, x)
  local s = 0
  for i = 1, n do
    local a = u
    if i == at then u = x end
    if a == x then s = s + 1000 end
    s = s + 1
    log[i] = a
  end
  return s
end
return f, function(x) u = x end]]
for c, x in ipairs{"str", 2.5, true, {1}, print, 7} do
  for base = 1, 3 do
  local log = {}
  local f, set = load(src)(log)
  for i = 1, 300 do set(base==1 and 1 or base==2 and 1.5 or "s") f(20, i%21, base==1 and 1 or base==2 and 2.5 or "t") end
  for _, at in ipairs{1, 7, 19, 20} do
    set(base==1 and 1 or base==2 and 1.5 or "s")
    print(c, base, at, f(20, at, x))
    for i = 1, 20 do io.write(type(log[i])=="table" and "T" or type(log[i]) == "function" and "F" or tostring(log[i]), " ") end print()
  end end
end
