-- Constructors with several nil fields list the others in stock Lua's order, that of the first call,
-- also when a collection came between two fields (t1.nilfield.dead) or a function gave the table a metatable
-- (t1.nilfield.meta).  A nil that no other key's place depends on takes just its own key away
-- (t1.nilfield.chain, .free); else the first one puts the later keys in, too (.first, .moved)
local function order (t)
  local s = {}
  for k in next, t do s[#s + 1] = k end
  return table.concat(s, " ")
end
local function names (f)  -- (other places in each)
  local s, two = {}, (f - 1) % 5 < 2
  for j = 1, f % 5 == 0 and 100 or two and 8 or 14 do
    s[j] = ("n%d_%d = %s"):format(f * 31 + j * 7, j, (two and j // 2 == 3 or not two and j % 3 == 0) and "y" or
                                  j == 2 and "g()" or "x")
  end
  return table.concat(s, ", ")
end
local bad = 0
for _, opt in ipairs{"step", "collect"} do for f = 1, 160 do
  local new = load("return function (x, y, g) return {" .. names(f) .. "} end")()
  for _, g in ipairs{function () return 1 end, function () collectgarbage(opt) return 1 end} do
    local first = order(new(1, nil, g))
    for i = 1, 20 do
      if order(new(i, nil, g)) ~= first then bad = bad + 1 end
    end
  end
end end
print("other orders:", bad)

local stored = {}
local mt = {__newindex = function (_, k, v) stored[#stored + 1] = k .. "=" .. tostring(v) end}
local function make (g, y) return {a = 1, b = y, c = g(), d = y, e = 5} end
for i = 1, 300 do make(function () return i end, nil) end
make(function ()  -- finds the table that is being made
  for i = 1, 9 do
    local _, v = debug.getlocal(2, i)
    if type(v) == "table" and rawget(v, "a") == 1 then setmetatable(v, mt) end
  end
end, nil)
print(table.concat(stored, " "))
