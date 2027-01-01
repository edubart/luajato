-- what a C function holds stays alive after its region is left: 'tostring' its argument, 'xpcall'
-- its function and handler; main thread and coroutine, tail calls, errors, traceback
collectgarbage("stop")
local n = 1500
local function run (kind, inco)
  local weak = setmetatable({}, {__mode = "v"})
  local list, vals, out = {}, {}, {}
  local f, g, h
  local hit = setmetatable({}, {__add = function ()
    f = nil h = nil collectgarbage()
    out[#out + 1] = tostring(weak.o ~= nil) .. " " .. tostring(weak.f ~= nil) .. " " .. tostring(weak.h ~= nil)
    if kind == "err" then error("E", 0) end
    if inco and kind ~= "str" then coroutine.yield() collectgarbage() out[#out + 1] = tostring(weak.o ~= nil) .. " " .. tostring(weak.f ~= nil) end
    local tb = debug.traceback("", 2):gsub("0x%x+", "") out[#out + 1] = select(2, tb:gsub("\n", "\n"))
    return 2
  end})
  for i = 1, n do vals[i] = 1 end vals[n] = hit
  local mt = {__tostring = function (o) local i = o.i list[i] = nil o = nil return "s" .. (vals[i] + 1) end}
  for i = 1, n do list[i] = setmetatable({i = i}, mt) end
  function g (i) list[i] = nil return vals[i] + 1 end
  function f (i) return g(i) end
  function h (e) return "H" .. tostring(e) end
  weak.o, weak.f, weak.h = list[n], f, h
  local s = 0
  local function body ()
    for i = 1, n do
      if kind == "str" then local x = tostring(list[i]) s = s + #x
      else local ok, r = xpcall(f, h, i) if ok then s = s + r else out[#out + 1] = tostring(r) end end
    end
  end
  if inco then local co = coroutine.wrap(function () body() return 1 end) repeat until co() else body() end
  print(kind, inco, s, table.concat(out, " | "))
end
for _, k in ipairs{"str", "xp", "err"} do for _, c in ipairs{false, true} do run(k, c) end end
