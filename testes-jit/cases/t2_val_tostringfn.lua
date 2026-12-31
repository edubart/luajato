-- 'tostring' of an object whose '__tostring' is a Lua function: that is in the region, and what
-- it does there is as if 'tostring' had called it
local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(i, ...) end
  print(name, r, f(300, ...), f(20, ...))
end
local function class (f) local C = {__tostring = f}; C.__index = C; return C end
local function objects (C, n)
  local t = {}
  for i = 1, n or 8 do t[i] = setmetatable({name = "n" .. i, x = i, y = i / 2}, C) end
  return t
end
local function sum (n, t)
  local h, s = 0
  for i = 1, n do
    s = tostring(t[i % #t + 1])
    h = (h * 31 + #s + s:byte(-1)) & 0xffffff
  end
  return s .. " " .. h
end
local Name = class(function (o) return o.name end)
local Pair = class(function (o) return "(" .. o.x .. ", " .. o.y .. ")" end)
run("field", sum, objects(Name))
run("concat", sum, objects(Pair))
run("format", sum, objects(class(function (o) return ("%s=%d"):format(o.name, o.x) end)))
run("no parameter", sum, objects(class(function () return "nothing" end)))
run("more", sum, objects(class(function (o, a, b) return a == nil and b == nil and o.name or "?", 1, 2 end)))
run("vararg", sum, objects(class(function (...) return select("#", ...) .. (...).name end)))
run("loses it", sum, objects(class(function (o) local s = o.name; o = nil; return s end)))
run("other calls", sum, objects(class(function (o) return tostring(o.x) .. tostring(o.y) .. #tostring(o.name) end)))
run("tail", sum, objects(class(function (o) return Pair.__tostring(o) end)))
run("nested", sum, objects(class(function (o) return "<" .. tostring(setmetatable({x = o.x, y = 1}, Pair)) .. ">" end)))
run("loop", sum, objects(class(function (o) local s = 0; for i = 1, o.x do s = s + i end; return "s" .. s end)))
run("closure", sum, objects(class(function (o) local f = function () return o.name end; return f() end)))

-- how it is called and what becomes of its result
local objs = objects(Name)
local function ret (o) return tostring(o) end
local function more (o) return 1, tostring(o) end
run("returned", function (n) local s; for i = 1, n do s = ret(objs[i % 8 + 1]) end return s end)
run("returned 2", function (n) local s, k; for i = 1, n do k, s = more(objs[i % 8 + 1]) end return s .. k end)
local Late = class(function (o) if o.x > 290 then o.y = o.x .. "" elseif o.x > 40 then return o.x end return o.name end)
run("returned late", function (n, o)
  local c = 0
  for i = 1, n do o.x = i; c = c + #ret(o) + #select(2, more(o)) end
  return c
end, setmetatable({name = "nn"}, Late))
run("results", function (n)
  local c = 0
  for i = 1, n do
    local a, b = tostring(objs[i % 8 + 1])
    tostring(objs[i % 8 + 1])
    if a and b == nil then c = c + select("#", tostring(objs[1])) + #{tostring(objs[2])} end
  end
  return c
end)
run("arguments", function (n) local s; for i = 1, n do s = tostring(objs[i % 8 + 1], i) end return s end)
run("new", function (n) local c = 0; for i = 1, n do c = c + #tostring(setmetatable({x = i, y = 2.5}, Pair)) end return c end)
run("classes", sum, {objs[1], objects(Pair)[3], objs[2], setmetatable({}, class(function () return "third" end)), 5, "str", true, 2.5})

-- no string
for _, v in ipairs{12, 2.5, false, "nil", "table", "none"} do
  local late = false
  local f = v == "none" and function (o) if late then return end return "s" end or
            v == "nil" and function (o) if late then return nil end return "s" end or
            v == "table" and function (o) if late then return {} end return "s" end or
            function (o) return late and v or "s" end
  local o = setmetatable({}, class(f))
  print(v, pcall(function () for i = 1, 200 do late = i > 150; local s = tostring(o); if s ~= "s" and i == 200 then return type(s), s end end end))
  late = true
  print(v, pcall(function () local r; for i = 1, 200 do r = select(2, pcall(tostring, o)) end return r end))
  print(v, pcall(function () local r; for i = 1, 200 do r = tostring(o) end return type(r), r end))
end

-- the region leaves inside of it, after a store: an item has another type
local Field = class(function (o) o.n = o.n + 1; return o.v[o.n] end)
local list = {}; for i = 1, 200 do list[i] = "abc" end
local one = setmetatable({v = list, n = 0}, Field)
local Yields = {__concat = function (a, b) coroutine.yield("in __concat") return "yielded" end,
                __index = function (o, k) if coroutine.isyieldable() then coroutine.yield("in __index") end return "indexed" end}
local Cat = class(function (o) o.n = o.n + 1; return "<" .. o.v[o.n] .. ">" end)
local cat = setmetatable({v = list, n = 0}, Cat)
for _, v in ipairs{12, 2.5, false, {}, setmetatable({}, Yields), "nil"} do
  local w = v ~= "nil" and v or nil
  for k, o in ipairs{one, cat} do
    local function loop (n, get)
      local s, c = nil, 0
      for i = 1, n do
        s = get(o); c = c + #s
      end
      return s, c
    end
    for j, get in ipairs{function (o) return tostring(o) end, function (o) local s = tostring(o); return s end,
                         function (o) local ok, s = pcall(tostring, o); return ok and s or "error" end,
                         function (o) return o.n % 3 == 0 and tostring(o) or (select(2, pcall(function (o) return (tostring(o)) end, o))) end} do
      o.n = 0; loop(150, get); o.n = 0; list[190] = w
      io.write(j, " ", tostring(select(2, pcall(loop, 200, get))):gsub("0x%x+", "ADDR"), " ")
      o.n = 0
      local co = coroutine.wrap(function () return pcall(loop, 200, get) end)
      print(co()); print(o.n); list[190] = "abc"
    end
  end
end

-- the rest of it can not yield
do
  local o = setmetatable({v = list, n = 0}, class(function (o)
    o.n = o.n + 1
    local s = o.v[o.n]
    if s ~= "abc" then s = coroutine.yield(s) end
    return s
  end))
  local function loop (n) local c = 0; for i = 1, n do c = c + #tostring(o) end return c end
  loop(150); o.n = 0; list[190] = "other"
  local co = coroutine.wrap(function () return pcall(loop, 200) end)
  print(co()); print(o.n); list[190] = "abc"
end

-- errors, where they come from, and what is on the stack then
local bad = setmetatable({x = 1}, class(function (o) if o.x > 190 then local y = o.y.z end return "ok" end))
print(pcall(function () for i = 1, 200 do bad.x = i; tostring(bad) end end), bad.x)
bad.x = 1
print(xpcall(function () for i = 1, 200 do bad.x = i; tostring(bad) end end, debug.traceback))
local info = {}
local spy = setmetatable({on = false}, class(function (o)
  if o.on then
    for l = 1, 3 do local i = debug.getinfo(l, "Slnt"); info[l] = table.concat({i.what, tostring(i.name), i.namewhat, i.currentline, tostring(i.istailcall)}, " ") end
  end
  return "spy"
end))
print(pcall(function () for i = 1, 200 do spy.on = i == 180; tostring(spy) end end))
print(info[1], info[2], info[3])

-- it can't yield, and it nests as deep as there are C calls
local y = setmetatable({}, class(function () coroutine.yield(1); return "y" end))
print(coroutine.resume(coroutine.create(function () for i = 1, 200 do tostring(i > 150 and y or bad.x) end end)))
local yields = setmetatable({}, class(function (o) if o.now then coroutine.yield(1) end return "y" end))
print(coroutine.resume(coroutine.create(function () for i = 1, 200 do yields.now = i > 150; tostring(yields) end end)))
local co = coroutine.wrap(function () local s; for i = 1, 200 do s = tostring(objs[i % 8 + 1]); if i % 90 == 0 then coroutine.yield(s) end end return "end" end)
print(co(), co(), co())
local deep = setmetatable({}, class(function (o) o.d = o.d + 1; if o.d == o.max then return "deep" .. o.d end return tostring(o) end))
for i = 1, 60 do deep.d, deep.max = 0, 20; tostring(deep) end
print(tostring(deep.d), (function () deep.d, deep.max = 0, 150; return tostring(deep) end)())
deep.d, deep.max = 0, -1
print(select(2, pcall(tostring, deep)):match("C stack overflow"))

-- others in their places, late
run("changed", function (n)
  local s, c = nil, 0
  local C = class(function (o) return "a" .. o.x end)
  local o = setmetatable({x = 1}, C)
  for i = 1, n do
    if i == 200 then C.__tostring = function (o) return "bb" .. o.x end
    elseif i == 220 then C.__tostring = nil; C.__name = "Name"
    elseif i == 240 then C.__tostring = function (o) return "ccc" .. o.x end
    elseif i == 260 then setmetatable(o, Name); o.name = "dddd" end
    s = tostring(o)
    c = c + (s:find("0x") and 7 or #s)
  end
  return c
end)
local tostring0 = tostring
run("replaced", function (n)
  local c = 0
  for i = 1, n do
    if i == 200 then tostring = function (o) return o.name .. "!" end end
    c = c + #tostring(objs[i % 8 + 1])
  end
  tostring = tostring0
  return c
end)
