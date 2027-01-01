-- a program that looks at all that the registry leads to, with functions inlined in regions
-- whose tables are not made: what the JIT keeps there are values like others
local function point (x, y) return {x = x, y = y} end
local function add (a, b) return point(a.x + b.x, a.y + b.y) end
local function work (n)
  local p = point(0, 0)
  for i = 1, n do p = add(p, point(i, 1)) end
  return p
end
local r
for _ = 1, 200 do r = work(1000) end
print(r.x, r.y)

local seen, odd = {}, {}
local types = {["nil"] = true, number = true, string = true, boolean = true, table = true,
               ["function"] = true, userdata = true, thread = true}
local function walk (v)
  if v == nil or seen[v] then return end
  seen[v] = true
  if not types[type(v)] or #tostring(v) == 0 then odd[#odd + 1] = type(v) end
  walk(debug.getmetatable(v))
  if type(v) == "table" then
    for k, x in next, v do walk(k); walk(x) end
  elseif type(v) == "function" then
    local info = debug.getinfo(v, "SLnu")
    if info.what ~= "C" and info.nups == 0 and info.source == "=?" then
      assert(v() == nil)  -- (it can be called, and dumped)
      assert(load(string.dump(v), "", "b"))()
    end
    for i = 1, info.nups do local _, x = debug.getupvalue(v, i); walk(x) end
  end
end
walk(debug.getregistry())
collectgarbage()
print(#odd, odd[1])
for _ = 1, 20 do r = work(1000) end
print(r.x, r.y)
