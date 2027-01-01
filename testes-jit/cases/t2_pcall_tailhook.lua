-- 'return pcall(f)', 'return xpcall(f, h)' and 'return tostring(t)' in a region that is left
-- inside of what they call, where a hook is set: it sees no instruction after them in the caller
local n = 0
local box = {v = 1}
local function show (e, l) io.write(e, " ", l or "", "\n") end
local function count () n = n + 1 end
local hooks = {
  function () debug.sethook(show, "l") return 0 end,
  function () debug.sethook(function (e) show(e, debug.getinfo(2, "l").currentline) end, "r")
              return 0 end,
  function () debug.sethook(count, "", 1) return 0 end,
}
local sum = 0
local function f (x)
  sum = sum + x
  return box.v + 1
end
local t = setmetatable({}, {__tostring = function () return "" .. box.v + 1 end})
local calls = {
  function (x)
    return pcall(f,
                 x)
  end,
  function (x)
    return xpcall(f, print,
                  x)
  end,
  function ()
    return tostring(
      t)
  end,
  function (x, ...)
    return pcall(f,
                 x, ...)
  end,
}
local keep, two = nil, {}
calls[#calls + 1] = function (x)  -- (a variable to be closed)
  local y = x
  keep = function () y = y + 1 return y end
  return pcall(f,
               x)
end
local function before (x)
  return pcall(f,
               x)
end
calls[#calls + 1] = function (x)  -- (C code calls the function)
  two[1], two[2] = x, x + 1
  table.sort(two, before)
end
local function run (g, hook)
  box.v = 1; n = 0
  for i = 1, 1500 do
    if i == 1500 then box.v = setmetatable({}, {__add = hook}) end
    g(i, i, i)
  end
  debug.sethook()
end
for c, g in ipairs(calls) do
  for h, hook in ipairs(hooks) do run(g, hook); print(c, h, n, sum, c == 5 and keep()) end
end
