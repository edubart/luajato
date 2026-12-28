-- closures that are not made (ljit_v_fn.c), when their region is left: they are made with
-- the variables of the frames that are there, shared as they are in Lua
local function each (t, f) for i = 1, #t do f(t[i], i) end end
local L = {1, 2, 3, 4}
local seen = {}

-- what the closures at one place share, and their variables' names and values
local function look (...)
  local ids, r = {}, {}
  for a = 1, select("#", ...) do
    local f = select(a, ...)
    for k = 1, 9 do
      local name, v = debug.getupvalue(f, k)
      if not name then break end
      local id = debug.upvalueid(f, k)
      if not ids[id] then ids[#ids + 1] = id; ids[id] = #ids end
      r[#r + 1] = name .. ids[id] .. "=" .. (type(v) == "number" and v or type(v))
    end
  end
  seen[#seen + 1] = table.concat(r, " ")
end

-- an exit by another type in the middle, with one, two and nested closures
local function mid (n, odd)
  local s = 0
  for i = 1, n do
    local v = i
    local function inc (d) v = v + d end
    local function get () return v end
    inc(1)
    local x = L[i % 4 + 1]
    if i == odd then x = "7" end
    s = s + x
    inc(x); s = s + get()
    if i == odd then look(inc, get); inc(1); s = s + get() end
  end
  return s
end
local function frames (n, odd)
  local s = 0
  for i = 1, n do
    local w = i
    each(L, function (x, k)
      local u = x + w
      local function g (d) u = u + d; w = w + 1; return u end
      s = s + g(1)
      if i == odd and k == 2 then look(g); s = s + g("2") end
      s = s + g(1)
    end)
  end
  return s
end
-- variables of a function that has returned: values, closures and tables of it
local function make (a, f) local t = {a} return function (y) return f(y) + a + t[1] end end
local function gone (n, odd)
  local s = 0
  for i = 1, n do
    local g = make(i, function (y) return y * 2 end)
    s = s + g(1)
    if i == odd then look(g); s = s + g("3") end
    s = s + g(i)
  end
  return s
end
local function outer (a)
  local function get () return a end
  return function (y) return get() + y end
end
local function kept (n, odd)
  local s = 0
  for i = 1, n do
    local g = outer(i)
    s = s + g(1)
    if i == odd then look(g); s = s + g(0.5) end
  end
  return s
end
-- of the closure that runs
local function own (n, odd)
  local s, c = 0, 0
  local function run (i)
    local function h (d) c = c + d; return c end
    if i == odd then look(run, h) end
    return h(1)
  end
  for i = 1, n do s = s + run(i) end
  return s + c
end
-- changed by 'debug' after they were made; an error's traceback
local function changed (n, odd)
  local s = 0
  for i = 1, n do
    local v = i
    local function f (d) return v + d end
    s = s + f(1)
    if i == odd then debug.setupvalue(f, 1, 1000); s = s + v end
    s = s + f(1)
  end
  return s
end
local function fails (n, odd)
  for i = 1, n do
    local v = i
    each(L, function (x) if i == odd then v = nil end; v = v + x end)
  end
end
-- collections while it is made, and after
local function collect (n, odd)
  local s = 0
  for i = 1, n do
    local v = {i}
    local function f (d) return v[1] + d end
    s = s + f(1)
    if i % odd == 0 then collectgarbage("step"); collectgarbage(); s = s + f("1") end
    s = s + f(2)
  end
  return s
end
-- left inside of a coroutine
local function yields (n, odd)
  local co = coroutine.wrap(function ()
    local s = 0
    for i = 1, n do
      each(L, function (x) if i == odd then coroutine.yield(s) end s = s + x end)
    end
    return s
  end)
  local s = 0
  for _ = 1, 5 do s = s + co() end
  return s
end

for name, f in pairs{mid = mid} do for k = 1, 40 do f(8, 0) end; print(name, f(200, 100), f(200, 150)) end
for k, f in ipairs{frames, gone, kept, own, changed, yields} do
  for _ = 1, 40 do f(8, f == yields and 3 or 0) end
  print(k, f(200, 100), f(200, 150), f(90, 1))
end
for _ = 1, 40 do fails(8, 0) end
print(pcall(fails, 200, 100))
for _ = 1, 10 do collect(20, 100) end
print(collect(300, 60))
for k, s in ipairs(seen) do print(k, s) end

-- a hook that looks at the variables of all frames
local got = 0
local function hooked (n)
  local s = 0
  for i = 1, n do
    local v = i
    each(L, function (x) v = v + x; s = s + v end)
  end
  return s
end
for _ = 1, 40 do hooked(8) end
debug.sethook(function ()
  for l = 2, 6 do
    if not debug.getinfo(l, "l") then break end
    for k = 1, 20 do
      local name, f = debug.getlocal(l, k)
      if not name then break end
      if name == "f" then local _, v = debug.getupvalue(f, 1); got = got + (v and 1 or 1000000) end
    end
  end
end, "", 97)
print(hooked(300)); debug.sethook(); print(got > 0, got < 1000000)
