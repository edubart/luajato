-- an inlined 'xpcall': its handler and what it returns when the region leaves inside of it
local log = {}
local function keep (m) log[#log + 1] = debug.traceback(tostring(m), 1); return m end
local handlers = {
  function (m) return m end, function (m) return "h:" .. tostring(m), 2 end, debug.traceback,
  function (m) error(m) end, function () end, keep,
  setmetatable({}, {__call = function (_, m) return m end}),
}
local list = {}
for i = 1, 200 do list[i] = i end
local n = 0
local callees = {
  function (a, b) n = n + 1; return list[a] + 1 end,
  function (a, b) n = n + 1; local x = list[a]; if x ~= a then x = coroutine.yield(x) end return b, x, a end,
  function (a, b) n = n + 1; if list[a] ~= a then error("no") end end,
  function (a, b) n = n + 1; local x = list[a]; if x ~= a then coroutine.yield(x); error({}) end return x end,
  function (a, b) n = n + 1; local x = list[a]; if x ~= a then return n, debug.traceback("tb", 1), x end return n end,
}
local ways = {
  function (f, h, a, b) local ok, x, y = xpcall(f, h, a, b); return ok, x, y end,
  function (f, h, ...) return xpcall(f, h, ...) end,
  function (f, h, a, b) return a, h, select("#", xpcall(f, h, a, b)) end,
  function (f, h, a, b) if xpcall(f, h, a, b) then return "ok" end return "error" end,
  function (f, h, a, b) local t = {xpcall(f, h, a, b)}; return t[1], t[2], t[3] end,
}
local function show (...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = tostring(t[i]):gsub("0x%x+", "ADDR"):gsub("00%x%x%x%x%x%x%x%x%x%x%x+", "ADDR"):gsub("builtin: %x+", "ADDR") end
  return table.concat(t, " ", 1, t.n)
end
for w, way in ipairs(ways) do
  for c, f in ipairs(callees) do
    for k, h in ipairs(handlers) do
      local function loop (e)
        local last
        for i = 1, e do
          local x, y, z, u = way(f, h, i, 2.5)
          if i >= 190 then last = show(x, y, z, u) end
        end
        return last
      end
      list[190] = 190
      print(w, c, k, pcall(loop, 150)); n = 0
      for _, v in ipairs{false, 0.5} do
        list[190] = v
        print(pcall(loop, 190)); print(n)
        local co = coroutine.create(loop)
        local ok, r = coroutine.resume(co, 190)
        if coroutine.status(co) == "suspended" then io.write(show("yields", r, "")); ok, r = coroutine.resume(co, "resumed") end
        print(show(ok, r, n, #log, log[#log])); log = {}
      end
    end
  end
end

-- errors of the wrong use
print(pcall(function () for i = 1, 200 do xpcall(callees[1], i < 190 and keep or nil, i) end end))
print(pcall(function () for i = 1, 200 do xpcall(callees[1]) end end))
