-- all results of an inlined 'pcall' go on: to a return, a call or a table
local function try (ok, ...) if ok then return "ok", ... end return "error", ... end
local function tail (f, ...) return pcall(f, ...) end
local function tail2 (f, a, b) local n = a; return pcall(f, n, b) end
local function vtail (f, ...) local a, b = ...; return pcall(f, a, b) end
local ways = {
  function (f, a, b) return tail(f, a, b) end,
  function (f, a, b) return tail2(f, a, b) end,
  function (f, a, b) return vtail(f, a, b) end,
  function (f, a, b) return try(pcall(f, a, b)) end,
  function (f, a, b) return select("#", pcall(f, a, b)), select(2, pcall(f, a, b)) end,
  function (f, a, b) local t = {pcall(f, a, b)}; return #t, t[1], t[2], t[3] end,
  function (f, a, b) return (pcall(f, a, b)) end,
  function (f, a, b) return tail(pcall, f, a, b) end,
  function (f, a, b) return tail(tail, f, a, b) end,
  function (f, a, b) return a, pcall(f, a, b) end,
}
local list = {}
for i = 1, 200 do list[i] = i end
local n = 0
local callees = {
  function (a, b) n = n + 1; return list[a] + 1 end,
  function (a, b) n = n + 1; return b, list[a], a end,
  function (a, b) n = n + 1; if list[a] == "none" then return end return a end,
  function (a, b) n = n + 1; local x = list[a] if x ~= a then x = coroutine.yield(x) end return x, x end,
  function (a, b) n = n + 1; local x = list[a] if x ~= a then return n, debug.traceback("tb", 1), x end return n end,
  function (a, b) n = n + 1; if list[a] ~= a then error({}) end end,
}
local function show (...)
  local t = table.pack(...)
  for i = 1, t.n do t[i] = tostring(t[i]):gsub("0x%x+", "ADDR"):gsub("00%x%x%x%x%x%x%x%x%x%x%x+", "ADDR") end
  return table.concat(t, " ", 1, t.n)
end
for w, way in ipairs(ways) do
  for c, f in ipairs(callees) do
    local function loop (k)
      local last
      for i = 1, k do
        local x, y, z, u = way(f, i, 2.5)
        if i >= 190 then last = show(x, y, z, u) end
      end
      return last
    end
    loop(150); n = 0
    for _, v in ipairs{false, "none", 0.5} do
      list[190] = v
      print(w, c, v, loop(190)); print(n)
      local co = coroutine.wrap(loop)
      local r = co(190)
      if r == v then r = co("resumed") end
      print(r, n)
      list[190] = 190; print(loop(200), n)
    end
  end
end

-- as many calls in one another as there may be
local function rec (k) if k == 0 then return 0 end return select(2, pcall(rec, k - 1)) + 1 end
for i = 1, 30 do rec(20) end
print(rec(150))
local function deep (k) local ok, v = tail(deep, k + 1); return ok and v or k end
print(deep(1), deep(1))

-- a variable that is closed: this 'pcall' is no tail call
local closed = 0
local mt = {__close = function () closed = closed + 1 end}
local function closes (f, a) local x <close> = setmetatable({}, mt); return pcall(f, a) end
for i = 1, 200 do local ok, v = closes(callees[1], i); if v ~= list[i] + 1 then print(i, ok, v) end end
print(closed)
