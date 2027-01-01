-- tiny functions, 250 in a program: a few statements over three variables, few constants and nil, with
-- 'if's, returns, loops of a few turns that are often left early, small tables, fields, items, calls of
-- small functions, of the function before and of themselves; a few have over 100 variables.  Each is called with a few combinations of its three conditions,
-- tables and functions until it is compiled, then with all of them, and again in another order, and in
-- a loop that may inline it: what
-- two ways bring to the place where they meet is right on some combinations only.
-- For fuzz.sh --gen tiny.  usage: lua fuzzgen_tiny.lua SEED [FUNCTIONS]
local seed, R, pick, w, finish, chance, percent = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local FNS = tonumber(arg[2]) or 250
if FNS == 40 then FNS = 250 end  -- (what fuzz.sh passes to all generators)
w [[
local up
local prev = function () end
local cls = {x = 7, y = false, m = function (o, v) return v end, get = function (o) return o.x end} cls.__index = cls
cls.__add = function (a, b) if type(b) == "table" then return a.x end return type(a) == "table" and a + a or b end
cls.__sub = function (a, b) return (prev(b == true, not a, a == b, a, type, 1)) end
cls.__eq = function (a, b) return a.x == b.x end
local names = {}
local function none () end
local function one (v) return v end
local function two (v, w) return w, v end
local function test (v, w) if v then return v end return w, 1 end
local function all (...) return ... end
local function first (t) return type(t) == "table" and t[1] or t end
local function deep (v, w, n) n = n or 0 if n > 2 then return v, n end return deep(w, v, n + 1) end
local function get (t, k) return t[k] end
local function set (t, k, v) t[k] = v end
local function iter (n, i) if i < n then return i + 1, i % 2 == 0 end end
local function sum (t) local s = 0 if type(t) == "table" then for i, v in ipairs(t) do if v == 3 then s = s + 1 end end end return s, t end
local function named (...t) return t.n, t[1], t["n\0"] end
local function call (v, w) if type(v) == "function" then return v(w) end return w end
local F = {one, two, test, none, all, first, deep, sum}
local G = {function (v, w) return {v, w} end, named, table.unpack, call, get}
for i, f in ipairs(F) do names[f] = "f" .. i end
names[cls], names[cls.m], names[cls.get] = "cls", "m", "get"
for i, f in ipairs(G) do names[f] = "g" .. i end
local function T (k)  -- the tables: new ones for each call
  if k == 1 then return {5, false, 3, x = 1, y = 2} end
  if k == 2 then return {x = false, y = "s"} end
  if k == 3 then return setmetatable({"a", 2.5, x = 0}, cls) end
  if k == 4 then return setmetatable({["a name of more than forty characters, no short string"] = false}, cls) end
  return {y = 0.5, x = function (v) return v end, false, 1, "s", true, 2.5, false, 7, false, 9, true, ["a name of more than forty characters, no short string"] = 3}
end
local H, order
local ids, floats, n = {}, {}, 10
local function id (t, v) n = n + 7 t[v] = n return n end
for _, k in ipairs{"x", "y", "z", "n"} do id(ids, k) end  -- (not in the order of 'next')
for i = -9, 9 do id(ids, i) end
local function mix (v, depth)
  local h
  if v == nil then h = 1
  elseif type(v) == "table" and not names[v] then
    h = getmetatable(v) and 2 or 3
    if (depth or 0) < 2 then
      depth = (depth or 0) + 1
      for i = 1, 3 do mix(rawget(v, i), depth) end
      if v[4] ~= nil then for i = 4, 10 do mix(v[i], depth) end end
      mix(rawget(v, "x"), depth) mix(rawget(v, "y"), depth) mix(rawget(v, "z"), depth) mix(rawget(v, "n"), depth)
      for k in next, v do order = order * 31 + (ids[k] or id(ids, k)) end
    end
  elseif type(v) == "function" and not names[v] then h = 4
  elseif math.type(v) == "float" then h = v == 0 and (1 / v < 0 and 5 or 6) or floats[v] or id(floats, v)
  else h = ids[v] or id(ids, v) end
  H = (H * 31 + h) & 0xffffffffffff
end
local function run (i, n, few, f, hot)  -- n: how many combinations differ
  local orders, odd = {}, 0
  local sum = 0
  local function call (c)
    local t = T(c // 8 % 5 + 1)
    up = c % 3 == 0 and 1 or nil
    H, order = 0, 0
    local ok, a, b, d = pcall(f, c & 1 == 1, c & 2 == 2, c & 4 == 4, t, (c % 11 == 0 and G[c // 11 % 5 + 1] or F[c // 40 + 1]), 0)
    if not ok then a = tostring(a):gsub("0x%x+", "") end
    mix(ok) mix(a) mix(b) mix(d) mix(t) mix(up)
    sum = (sum * 33 + H) & 0xffffffffffff
    -- (the order of 'next' goes by the hash seed: it is compared with that of the first call)
    if orders[c] and orders[c] ~= order then odd = odd + 1 end
    orders[c] = orders[c] or order
  end
  for r = 1, 90 do call(few[r % #few + 1]) end
  for c = 0, n - 1 do call(c) end
  for c = n - 1, 0, -7 do call(c) end
  for r = 1, 20 do call(few[r % #few + 1]) end
  for c = 0, n - 1, 3 do call(c * 7 % n) end
  for r = 1, 3 do
    for k = 1, 5 do
      local ok, a = pcall(hot, n > 40 and 120 or 60, T(k))
      sum = (sum * 33 + (ok and a or 1)) & 0xffffffffffff
    end
  end
  prev = f
  print(i, sum, odd > 20)  -- (a few may differ in stock Lua, too: collected keys)
end]]
if chance(2) then w "collectgarbage 'generational'" else w "collectgarbage 'incremental'" end
local vars, consts, budget, obj, loops
local add, uses = w, false
function w (s) uses = uses or s:find "%f[%w]f%f[%W]" add(s) end  -- (does it use 'f'?)
local palette = {"0", "0.0", "1", "false", "true", "'a'", "''", "-1", "2.5", "{}", "-0.0", "1.0", "one", "'n'"}
local function var () return pick(vars) end
local inloop
local wide = chance(2)  -- half of the programs keep to few forms, so that these meet more often
local function key ()
  if wide and inloop and chance(3) then return "[i" .. pick{"", " + 1", " - 1", " + " .. R(2, 9), " - " .. R(2, 9)} .. "]" end
  return pick{".x", ".x", ".y", ".z", "[1]", "[2]", "[3]", ".n", wide and '["a name of more than forty characters, no short string"]' or ".x"} end
local function tab () return obj and chance(2) and obj or chance(12) and var() or "t" end
local function val (d)
  local r = R(20)
  if r <= 6 then return var() elseif r <= 11 then return pick(consts)
  elseif r <= (wide and 13 or 14) then return tab() .. key()
  elseif r == 14 and wide then return (chance(2) and pick{"%s + %s", "%s - %s"} or "(%s):get()"):format(tab(), pick{"t", var(), "1", "true"})
  elseif r == 15 then return ("get(%s, %s)"):format(tab(), pick{"'x'", "'x'", "1", "2", "'z'"})
  elseif r == 16 then return "up" elseif r == 17 then return "nil"
  elseif (d or 0) > 0 then return var() end
  if r == 18 then return ("%s and %s"):format(pick{"c", "d", "e", var()}, val(1)) end
  if r == 19 then return ("%s or %s"):format(var(), val(1)) end
  return ("f(%s, %s)"):format(val(1), val(1))
end
local function cond ()
  local r, v = R(14), var()
  if r <= 5 then return pick{"c", "d", "e", "not c", "not d"} elseif r == 6 then return v
  elseif r == 7 then return "not " .. v elseif r == 8 then return v .. pick{" == nil", " ~= nil"}
  elseif r == 9 then return v .. " == " .. pick(consts) elseif r == 10 then return ("type(%s) == 'number'"):format(v)
  elseif r == 11 then return ("%s == %s"):format(v, var()) elseif r == 12 then return tab() .. key()
  elseif r == 13 then return ("%s and %s"):format(pick{"c", "d", "e"}, v) end
  return ("%s or %s"):format(pick{"c", "d", "e"}, v)
end
local function results ()
  local r = R(13)
  if r <= 6 then return ("%s, %s"):format(var(), var()) elseif r <= 8 then return obj or val()
  elseif r == 9 then return ("f(%s, %s)"):format(var(), var()) elseif r == 10 then return ("{%s, %s}"):format(var(), val(1))
  elseif r == 11 then return "" elseif r == 12 then return var() .. pick{", f(t)", ", f(" .. var() .. ")"} end
  return val()
end
local block
local function stat (ind, loop)
  budget = budget - 1
  local p = ("  "):rep(ind)
  local r = R(100)
  if r <= 24 then w(p .. var() .. " = " .. val())
  elseif r <= 46 then
    w(p .. "if " .. cond() .. " then")
    block(ind + 1, loop)
    if chance(2) then w(p .. "else") block(ind + 1, loop) end
    w(p .. "end")
  elseif r <= 60 and loops < 3 then
    loops = loops + 1
    local n = "n" .. loops
    local k = R((loop or not wide) and 8 or 12)
    w(p .. (k == 1 and "for i = 1, 3 do" or k == 2 and "for _, v in ipairs(t) do" or k == 3 and "for i, v in iter, 3, 0 do"
      or k == 4 and "for i = 2, 1, -1 do" or k == 5 and "repeat " .. n .. " = " .. n .. " + 1"
      or k == 9 and "for i = 1, #t do" or k == 10 and "for i = 1, 12 do" or k == 11 and "for i, v, z in " .. pick{"ipairs(t)", "pairs{x = 1}", "pairs{1, 2, 3}"} .. " do" or k == 12 and "for i = 2, 9, 2 do"
      or k == 6 and "while true do " .. n .. " = " .. n .. " + 1 if " .. n .. " > 3 then break end"
      or "while " .. n .. " < 3 do " .. n .. " = " .. n .. " + 1"))
    if (k == 2 or k == 3 or k == 11) and chance(2) then w(p .. "  " .. var() .. " = " .. (k == 11 and pick{"v", "z"} or "v")) end
    if k == 11 then w(p .. "  z = " .. var() .. " if i == 9 then break end") end  -- (the list may grow)
    local old = inloop
    inloop = k ~= 2 and k <= 4 or k >= 9
    block(ind + 1, true)
    inloop = old
    if chance(3) then w(p .. "  " .. pick{"break", "break", "do return " .. results() .. " end"}) end  -- (every turn leaves)
    w(p .. (k == 5 and "until " .. n .. " >= 2 or " .. cond() or "end"))
  elseif r <= 70 then w(p .. tab() .. key() .. " = " .. val())
  elseif r <= 73 then w(("%sset(%s, %s, %s)"):format(p, tab(), pick{"'x'", "1", "'z'", "2"}, val(1)))
  elseif r <= 79 then w(("%s%s, %s = f(%s, %s)"):format(p, var(), var(), val(1), val(1)))
  elseif r <= 83 then w(("%s%s = %s"):format(p, var(), pick{"{f(%s)}", "{%s}", "{x = %s, y = 1}", "{f(t)}", "{f(t, %s)}", "{b, f(t, %s)}", "{x = 1, x = %s}"}:format(val(1))))
  elseif r <= 86 then w(("%sup = %s"):format(p, val(1)))
  elseif r <= 89 then w(("%s%s, %s = %s, %s"):format(p, "a", "b", "b", val(1)))
  elseif r == 90 then w(("%sfor _ in pairs(t) do %s = %s end"):format(p, var(), pick(consts)))  -- (in no order)
  elseif r <= 92 then w(("%sdo local g = function () %s end g() end"):format(p, pick{var() .. " = " .. val(1), "return " .. var()}))
  elseif r <= 94 then w(("%sif n0 < 2 then %s, %s = self(%s, d, e, %s, n0 + %d) end"):format(p, var(), var(), pick{"c", "d", "not c", "e"}, wide and chance(3) and var() .. ", f" or "t, f", loop and 2 or 1))
  elseif r <= 96 then w(("%sif n0 < 2 then %s, %s = prev(%s, d, e, %s, f, n0 + %d) end"):format(p, var(), var(), pick{"c", "d", "not c", "e"}, tab(), loop and 2 or 1))
  elseif loop and chance(2) then w(("%sif %s then break end"):format(p, cond()))
  else w(("%sif %s then return %s end"):format(p, cond(), results())) end
end
function block (ind, loop)
  repeat if budget > 0 then stat(ind, loop) end until budget <= 0 or chance(2)
end
for i = 1, FNS do
  vars = pick{{"a", "b"}, {"a", "b", "r"}, {"a"}, {"a", "b", "r"}}
  consts = {} for k = 1, R(3) do consts[k] = pick(palette) end
  budget, loops, obj = R(2, 9), 0, nil
  w("do local function self (c, d, e, t, f, n0)")
  w("  local a, b, r = " .. pick{"nil", pick(consts), "t.x", "t[1]", "up"} .. ", " .. pick{"nil", pick(consts), "t.y"} .. ", " .. pick(consts))
  if chance(20) then  -- (as many variables as the region compiler takes, or a few more)
    local s = {} for k = 1, R(95, 118) do s[k] = "p" .. k end
    w("  local " .. table.concat(s, ", ") .. " = c, d")
  end
  w "  local n1, n2, n3 = 0, 0, 0"
  uses = false
  if chance(3) then
    obj = "o"
    w("  local o = " .. pick{"{x = %s, y = %s}", "{%s, x = %s}", "{x = %s, y = nil, z = %s}", "setmetatable({x = %s, n = %s}, cls)", "{%s, %s}"}:format(val(1), val(1)))
  end
  while budget > 0 do stat(1) end
  w("  return " .. (obj and chance(3) and obj .. ", a, b" or pick{"a, b, r", "a, b", "r, a", results()}))
  local n = uses and 320 or 40
  local few = {} for k = 1, R(6) do few[k] = R(0, n - 1) end
  w "end local function hot (n, t)"
  w "  local s = 0"
  w("  for c = 0, n do local a, b = self(c & 1 == 1, c & 2 == 2, c & 4 == 4, t, " .. pick{"one", "two", "all", "F[c // 8 % 8 + 1]"} .. ", 0)")
  w "    s = (s * 5 + (a and 1 or 0) + (b == nil and 2 or a == b and 3 or 0)) & 0xffffffffff"
  w("  end return s end run(" .. i .. ", " .. n .. ", {" .. table.concat(few, ", ") .. "}, self, hot) end")
end
finish()
