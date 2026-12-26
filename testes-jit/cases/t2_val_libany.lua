-- Library functions in regions with values of any type, with positions in lists, and the
-- raw functions: ljit_v_lib.c (vtonumber, vmodf, vrawset, vchange, vnextof, vformat)
local modf, move, insert, remove = math.modf, table.move, table.insert, table.remove
local function show (v)
  if math.type(v) == "float" then return ("%.17g"):format(v) .. (v == 0 and 1 / v < 0 and "-" or "") end
  return type(v) == "table" and "T" or tostring(v)
end
local function list (t, n)
  local r = {}
  for i = 1, n or #t do r[i] = show(t[i]) end
  return "{" .. table.concat(r, " ") .. "}"
end
-- calls f(i, ...) for each of the values, many times, and shows what the last turn of each gave
local function each (name, f, vals, n)
  local out = {}
  for round = 1, 3 do
    for k = 1, n or #vals do
      local v = vals[k]
      local r
      for i = 1, 40 do r = table.pack(pcall(f, v, i)) end
      for j = 2, r.n do r[j] = show(r[j]):gsub("^.-:%d+: ", "") end
      out[k] = table.concat(r, ",", 2, r.n)
    end
  end
  print(name, table.concat(out, " | "))
end

local T = setmetatable({}, {__tostring = function () return "obj" end, __name = "N"})
local any = {1, 2.5, "10", "0x1p4", " 7 ", "x", "", true, false, {}, T, -0.0, 1 / 0, "1e1", "abc\0", math.mininteger, 2^53}
local nany = #any + 1  -- (and nil)

-- tonumber, tostring and string.format, of one type and of all in turn
each("tonumber", function (v) return tonumber(v) end, any, nany)
each("tonumber +", function (v) local n = tonumber(v) return n and n + 1 or "none" end, any, nany)
each("base", function (v, i) return tonumber(v, 16), tonumber("z" .. i, 36), tonumber("8", 8) end, any)
each("bad base", function (v) return tonumber("10", v) end, {2, 36, 10, 1, 37, 0, 2.0})
each("tostring", function (v) return type(v) == "table" and "" or tostring(v) .. "." end, any, nany)
each("tostring T", function (v) return tostring(v) end, {T, "s", T})
each("%s", function (v) return type(v) == "table" and "" or ("<%s>%5s"):format(v, v) end, any, nany)
each("%s T", function (v) return ("<%s>"):format(v) end, {T, "s", 1, T})
each("%q", function (v) return ("%q"):format(v) end, {1, "a\nb", 0.5, true, 1})
each("%c%i", function (v, i) return ("%c%i%%%5.1s"):format(v, i, "xyz") end, {65, "66", 67.0, "x"})
each("%d", function (v) return ("%d %x"):format(v, v) end, {1, 2.0, "3", 2.5, {}, true})
each("format 1", function (v) return ("%d%%"):format(v), ("100%%"):format() end, {1})
each("..", function (v) return "a" .. v .. "b" end, {1, 2.5, "x", 3, true, T})
do local t = {1, 2.5, "x", 4, 5.5, true, false}  -- items of all types
  local function run (n)
    local s, c = "", 0
    for i = 1, n do
      local v = t[i % 9 + 1]
      s = tostring(v) .. ("%s,"):format(v)
      c = (c * 31 + #s + (tonumber(v) or 7)) % 1000003
    end
    return s, c
  end
  for _ = 1, 4 do print(run(300)) end
end

do  -- tables that are made for the call alone
  local O = {__name = "N", __tostring = function (o) return "o" .. (o[1] or "") end, __index = {8, 9}}
  local function f (i)
    local t = {i, 2}
    return tostring(setmetatable({i}, O)), ("%s %5.1s"):format(setmetatable({}, O), i), tonumber({}) == tonumber({i}),
      rawlen({i, i}), rawget(setmetatable({}, O), 1), rawget({i}, 1), modf(#{i, i}), next({i}, 1), next({i}, nil),
      #rawset({}, 1, i), rawset({i}, "x", {i}).x[1], #move({1, 2, i}, 1, 3, 1, {}), move(t, 1, 2, 2, {i})[3], remove({i, 2}, 1)
  end
  local function g (i) local t = {i} insert(t, 1, {i}) insert(t, 2, setmetatable({}, O))
    return t[1][1], tostring(t[2]), remove(t, 2)[2], #t, ("%s|%s"):format(t[2], setmetatable({i}, O)) end
  for i = 1, 200 do f(i) g(i) end
  print(f(7)) print(g(8))
end

-- metatables of constants and strings that come late
do
  local function f (v) return tostring(v), ("%s"):format(v) end
  local function run (v) local a, b for i = 1, 200 do a, b = f(v) end return a, b end
  print(run(nil)) print(run(true)) print(run(3)) print(run("s"))
  for _, v in ipairs{true, 3, "s"} do
    local mt = getmetatable(v)
    if type(v) == "string" then mt.__tostring = function () return "meta" end
    else debug.setmetatable(v, {__tostring = function () return "meta" end}) end
    print(run(nil)) print(run(true)) print(run(3)) print(run("s"))
    if type(v) == "string" then mt.__tostring = nil else debug.setmetatable(v, nil) end
  end
  debug.setmetatable(nil, {__tostring = function () return "none" end})
  print(run(nil)) print(run(true))
  debug.setmetatable(nil, nil)
  print(run(nil))
end

-- math.modf: signs of zero, infinities, no integers, one or no result
local nan = 0 / 0
each("modf", function (v) local a, b = modf(v) return a, b ~= b and "nan" or b end,
     {3, -3, 2.5, -2.5, -0.0, 0.0, 1 / 0, -1 / 0, 1e300, -1e300, 2^63, -2^63, 2^53 + 2, 0.1, -0.9, "7.25", 7})
each("modf 1", function (v) return (modf(v)), math.type(modf(v)) end, {3, 2.5, -0.5, 1e30})
each("modf tail", function (v) return modf(v) end, {3, 2.5, 1e30})
each("modf nan", function () local a, b = modf(nan) return a ~= a, b ~= b end, {1})
do local s, u = 0, 0.0
  for i = 1, 500 do local a, b = modf(i * 0.37 - 90) s = s + a u = u + b end
  print(s, ("%.12g"):format(u), modf(1.5, 2))
end

-- rawget, rawset and rawlen, with metatables that would tell something else
local log = 0
local M = {__index = function (_, k) return k end, __newindex = function () log = log + 1 end, __len = function () return 99 end}
local function raws (t, n, k2)
  local c = 0
  for i = 1, n do
    local v = rawget(t, i % 7)
    c = c + (v or 100) + rawlen(t)
    rawset(t, i % 7, i)
    if rawset(t, "name", i) ~= t then c = -1 end
    rawset(t, k2, c)
    c = (c + rawget(t, "name") + (rawget(t, k2) and 1 or 0) + #t) % 1000003
  end
  return c
end
for _, k2 in ipairs{"other", 2.5, 8.0, 100, true, M, raws, "name", ("long"):rep(20)} do
  local a, b, d = {1, 2, 3}, setmetatable({1, 2, 3}, M), setmetatable({}, {__index = M})
  print(raws(a, 100, k2), raws(b, 100, k2), raws(d, 100, k2), raws(a, 9, k2), log, rawlen(a), rawlen(b), rawget(b, k2))
end
print(pcall(raws, {}, 50, nil)) print(pcall(raws, {}, 50, nan))
print(pcall(function () for i = 1, 100 do rawset(i > 90 and "s" or {}, 1, 2) end end))
print(pcall(function () for i = 1, 100 do rawlen(i > 90 and 5 or {}) end end))
do  -- a method that rawset changes, in a class that regions know; values of any type; nil
  local C = {} C.__index = C
  function C.get () return 1 end
  local function run (o, n) local s = 0 for i = 1, n do s = s + o:get() end return s end
  local o = setmetatable({}, C)
  print(run(o, 300))
  local function set (k, v) for i = 1, 100 do rawset(C, k, v) end end
  set("get", function () return 2 end) print(run(o, 300))
  set("__index", function () return function () return 3 end end) print(run(o, 300))
  set("get", nil) set("__index", nil) print(pcall(run, o, 3))
  local t = {}
  for i = 1, 300 do rawset(t, i % 5 + 1, any[i % nany + 1]) rawset(t, "k", any[i % 4 + 1]) end
  print(list(t, 5), t.k, next({}, nil))
  for i = 1, 300 do rawset(t, i % 9 + 1, nil) end
  print(list(t, 9), #t)
end
do  -- a constant field, stored by rawset between two reads
  local function f (t, n) local s = 0 for i = 1, n do s = s + t.x rawset(t, "x", i) s = s + t.x + (rawget(t, 1) or 5) rawset(t, 1, t.x) s = s + t[1] end return s end
  print(f({x = 1}, 300), f(setmetatable({x = 1, 7}, M), 300), f({x = 1, y = 2}, 9))
end

do  -- keys of any type, with values or new
  local function set (t, k, v) for i = 1, 100 do rawset(t, k, v) t[k] = v end return rawget(t, k) end
  local function get (t, ks) local s = "" for i = 1, 90 do local k = ks[i % #ks + 1] s = s:sub(-90) .. show(rawget(t, k)) end return s end
  local ks = {true, false, 2.5, 2.0, 2, "x", M, print, 1 / 0, 7}
  local t = setmetatable({}, M)
  for i, k in ipairs(ks) do io.write(show(set(t, k, i)), " ", show(set(t, k, nil)), " ", show(set(t, k, i * 0.5)), " ") end
  print(get(t, ks), get(t, {true}), get(t, {0.5}), get(t, {M}), log)
  local u = {}
  for i = 1, 300 do rawset(u, i % 8 * 0.25, i) rawset(u, i % 2 == 0, i) u[i % 3 == 0] = i u[i % 5 * 0.5] = i end
  for _, k in ipairs{0, 0.25, 0.5, 1, 1.5, 1.75, 2, true, false} do io.write(show(u[k]), " ") end print()
end

-- next with a key, in lists, hash parts and both; keys that are none
do
  local function all (t) local n, c, k, v = 0, 0 k, v = next(t)
    while k ~= nil do n = n + 1 c = c + (tonumber(v) or 3) k, v = next(t, k) end
    return n, c, k, v end
  local function keys (t) local n, k = 0, next(t) while k do n = n + 1 k = next(t, k) end return n end
  local function last (t, k) return next(t, k) end
  local ts = {{1, 2, 3}, {a = 1}, {5, 6, x = 7}, {}, {1, nil, 3}, {[2.5] = 1}, {[M] = "4", 1}, {n = false}, {true, "9"}}
  for _ = 1, 3 do
    for _, t in ipairs(ts) do for _ = 1, 30 do all(t) keys(t) end print(all(t)) print(keys(t)) end
  end
  for i = 1, 100 do last({1, 2}, 1) end
  print(last({1, 2}, 1)) print(last({1, 2}, 2)) print(select("#", last({1, 2}, 2)), select("#", last({1, 2})))
  print(pcall(last, {1, 2}, 3)) print(pcall(last, {1, 2}, "no")) print(pcall(last, {1, 2}, 1.0))
end

-- table.insert and table.remove with a position, and table.move
do
  local function ins (t, n) for i = 1, n do insert(t, 1, i) insert(t, #t, i * 0.5) insert(t, i % #t + 1, "s") end return #t end
  local function rem (t, n) local c = 0 for i = 1, n do
    local a, b = remove(t, 1), remove(t, #t // 2 + 1)
    c = c + (tonumber(a) or 3) * 2 + (tonumber(b) or 5) remove(t, #t + 1) remove(t, #t)
    if t[1] == nil then break end end return c, #t end
  local t = {1, 2, 3}
  print(ins(t, 60), list(t)) print(rem(t, 30)) print(list(t))
  print(ins(t, 5), rem(t, 200)) print(list(t))
  -- lists that are full, and empty ones
  local function full (n) local s = 0 for i = 1, n do local t = {i, i + 1} insert(t, 1, "a") insert(t, 3, 0.5)
    insert(t, 5, {}) insert(t, 5, i) s = s + #t + t[2] + t[3] + t[4] + t[5] + #t[1] + #t[6] end return s end
  local function empty (n) local s, z = 0, {[0] = 7} for i = 1, n do local t = {} s = s + (remove(t, 1) or 1) + (remove(z, 1) or 2)
    remove(t, 1) insert(t, 1, i) s = s + #t + (remove(t, 2) or 3) + remove(t, 1) + #t end return s, z[0], remove(z, 0), z[0] end
  for _ = 1, 3 do print(full(200), empty(200)) end
  print(pcall(function () local t = {1, 2, 3} for i = 1, 100 do insert(t, i < 90 and 2 or 500, i) end end))
  print(pcall(function () local t = {1, 2, 3} for i = 1, 100 do insert(t, 1, i) if i > 90 then remove(t, 500) end end end))
  local P = setmetatable({}, {__index = function (_, k) return k < 5 and k or nil end, __len = function () return 4 end})
  local function mv (a, f, e, p, b) local r for i = 1, 30 do r = move(a, f, e, p, b) end return r end
  local function own (...) local r for i = 1, 30 do r = move({1, 2.5, "x", true, 5, 6, 7}, ...) end return list(r) end
  local a = {1, 2.5, "x", true, 5, 6, 7}
  print(own(2, 4, 1), own(1, 3, 3), own(3, 6, 2), own(7, 7, 1), own(1, 3, 6)) print(mv(a, 1, 0, 9) == a, list(mv(a, 1, 7, 1, {})))
  print(list(mv(P, 1, 4, 2, {})), pcall(mv, a, 1, 2, 3, 4))
  local function copy (a, n, from) local c = 0
    for i = 1, 60 do local t = move(a, from, n, 1, {}) c = c + #t t[#t + 1] = i c = c + #t + (tonumber(t[1]) or 0) end return c end
  for n = 0, 7 do io.write(copy(a, n, 1), " ", copy(a, n, 2), " ") end
  print(copy({1, nil, 3}, 3, 1), copy({1, 2, 3}, 5, 1), copy({1, 2, 3, nil, nil, nil, 7}, 7, 1))
  local function holes () local o, h = "", move({1, nil, nil, nil, nil, nil, 7, 8, 9}, 1, 9, 1, {})
    for k in pairs(h) do o = o .. k end return o, #h end
  for i = 1, 60 do holes() end  -- (the order tells where the items are)
  print(holes())
  for i = 1, 60 do  -- into a table that has a hash part, or not from the start
    local t = move(a, 1, 3, 1, {n = i}) local u = move(a, 1, 3, 2, {}) local v = move(a, 1, 3, 1, setmetatable({}, M))
    if i == 60 then print(list(t), t.n, list(u, 4), rawlen(v), log) end
  end
  local function items (t, n) local s = 0  -- items that are known before and after
    for i = 1, n do s = s + t[1] insert(t, 1, i) s = s + t[1] + t[2] s = s + remove(t, 2) move(t, 2, 3, 1) s = s + t[1] * t[2] % 7 end return s end
  print(items({1, 2, 3, 4}, 300), items({1.5, 2, 3.5, 4}, 300))
end
-- a call on a way that did not run at first
do
  local function f (t, n, w) local s = 0
    for i = 1, n do if i % w == 0 then move(t, 1, 2, 2, t) s = s + tonumber("a", 16) + #("%s"):format(i) end s = s + t[1] + t[2] end return s end
  print(f({1, 2, 3}, 300, 1000), f({1, 2, 3}, 300, 1000), f({1, 2, 3}, 300, 7), f({1, 2, 3}, 300, 1))
end
