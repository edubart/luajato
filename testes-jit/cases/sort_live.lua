-- table.sort with an order function looks at its own arguments again in each step, as
-- Lua's does: 'debug.setlocal' may change them, and a third one does not stay alive
local function try (t, f)
  local ok, err = pcall(table.sort, t, f)
  print(ok, err, t[1], t[2], t[3], t[4])
end
local function change (v)  -- the order function of the 'sort' that called this one's caller
  assert(debug.setlocal(3, 2, v))
end
for _, items in ipairs{{2, 1}, {3, 1, 2}, {4, 2, 3, 1}, {1, 2, 3, 4}} do
  for when = 1, 5 do
    local n = 0
    try({table.unpack(items)}, function (a, b)
      n = n + 1
      if n == when then change(nil) end
      return a < b
    end)
  end
  -- not comparable without a function; and values with '__lt'
  try({"x", table.unpack(items)}, function (a, b) change(nil); return false end)
end
for _, v in ipairs{false, 5, "x", print} do  -- 'nil', no function, another function
  local function len ()
    debug.setlocal(2, 2, v or nil)
    return 2
  end
  try(setmetatable({2, 1}, {__len = len}), function (a, b) return a < b end)
end

local w = setmetatable({}, {__mode = "v"})
local function extra ()
  local t = {}
  w[1] = t
  return t
end
for n = 2, 5 do
  local t, seen = {}, 0
  for i = 1, n do t[i] = n - i end
  table.sort(t, function (a, b)
    collectgarbage(); collectgarbage()
    if w[1] then seen = seen + 1 end
    return a < b
  end, extra())
  print(n, seen, t[1], t[n])
end
