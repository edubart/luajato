-- a program that puts other values in the place of the function that the JIT has in the registry:
-- tables that regions do not make are still right when one is left
local code = [[
  local function point (x, y) return {x = x, y = y} end
  local function add (a, b) return point(a.x + b.x, a.y + b.y) end
  local function work (n)
    local p = point(0, 0)
    for i = 1, n do p = add(p, point(i, 1)) end
    return p
  end
  local r
  for _ = 1, 200 do r = work(100) end
  print(r.x, r.y)
]]
load(code)()

local own, key
for _, t in next, debug.getregistry() do
  if type(t) == "table" then
    for k, v in next, t do
      if type(v) == "function" and debug.getinfo(v, "S").source == "=?" then own, key = t, k end
    end
  end
end
for _, v in ipairs{true, load(code), function () end} do
  if own then own[key] = v end
  load(code)()  -- (new functions)
end
