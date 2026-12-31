-- steady.lua: loops for steady.sh.  usage: lua steady.lua [turns NAME PATTERN CALLS | long NAME PATTERN UNITS]
-- Without arguments: the list of all.
-- 'turns': a loop over 400 items with one operation, warmed up with items of one kind.  Then, by PATTERN,
--   same: they stay so;  odd: one item in 8 is of another kind;  other: all are;
--   leave: the loop, for a million items, always ends by 'break' after 20, one of them odd;
--   huge: the same with the limit 'math.huge', for one operation only;
--   call: the operation is in a function called under 'pcall', with odd items
-- 'long': one loop with UNITS statements of a kind;  PATTERN mixed: two of its variables change
--   between integers and floats
local E = {}  -- NAME = {expression, items, items of another kind, {before the loop}}
local function op (name, e, a, b, pre) E[#E + 1] = {name, e, a, b, pre} end
local I, F, S, N, T = "i", "i + 0.5", "'s' .. i % 8", "tostring(i % 50)", "{i, 5, x = i}"
local V = "setmetatable({i, 6, x = i, y = 1}, V)"
for _, o in ipairs{"+", "-", "*", "/", "%", "//", "^"} do
  op("x" .. o .. "3", "x " .. o .. " 3", I, F)
  op("x" .. o .. "x", "x " .. o .. " x", F, I)
  op("x" .. o .. "1 strings", "x " .. o .. " 1", I, N)
  op("x" .. o .. "1 objects", "x " .. o .. " 1", F, V)
end
for _, o in ipairs{"&", "|", "<<", ">>"} do op("x" .. o .. "5", "x " .. o .. " 5", I, "i + 0.0") end
for _, o in ipairs{"<", "<=", "=="} do
  op("x" .. o .. "9", "x " .. o .. " 9", I, F)
  op("x" .. o .. "x strings", "x " .. o .. " x", N, I)
  op("x" .. o .. "x objects", "x " .. o .. " x", V, I)
end
op("-x", "-x", I, F) op("-x objects", "-x", F, V) op("~x", "~x", I, "i + 0.0") op("not x", "not x", I, "false")
op("#x", "#x", T, S) op("#x objects", "#x", S, V)
op("concat", "x .. 'k'", S, I) op("concat numbers", "1 .. x", I, F) op("concat objects", "x .. 'k'", S, V)
op("x.x", "x.x", T, "{y = 1, x = i}") op("x.x objects", "x.x", T, V) op("x.z", "x.z", V, T)
op("x.x types", "x.x", T, "{x = 'a'}") op("x.x nil", "x.x", T, "{}") op("x[1]", "x[1]", T, "{i + 0.5}")
op("x[1] nil", "x[1]", T, "{}") op("x[1.5]", "x[1.5]", T, "{[1.5] = i}")
op("t[x]", "t[x]", "i % 8 + 1", S) op("t[x] floats", "t[x]", "i % 8 + 1", "i % 8 + 1.0") op("t[x] nil", "t[x]", "i % 8 + 1", "i + 100")
op("x field of string", "x.len", S, V) op("method", "x:get()", V, "setmetatable({x = 1, y = 2, z = 3}, W)")
op("method of numbers", "x:floor()", F, I, "debug.setmetatable(0, {__index = math})")
op("method of strings", "x:len()", S, N) op("x:sub", "x:sub(1, 1)", S, N) op("x:byte", "x:byte()", S, N)
op("call", "x(1)", "id", "math.abs") op("call objects", "x(1)", "id", V) op("call closures", "x(1)", "id", "function (y) return i end")
op("select", "select(2, 5, x)", I, S) op("select #", "select('#', x, 1)", I, S)
for _, f in ipairs{"floor", "ceil", "abs", "sqrt", "tointeger", "type", "sin", "max", "min"} do op("math." .. f, "math." .. f .. "(x)", F, I) end
op("math.max 2", "math.max(x, 7)", I, F) op("math.min 3", "math.min(x, 7, 9.5)", F, I) op("math.fmod", "math.fmod(x, 7)", I, F)
for _, f in ipairs{"type", "tostring", "tonumber", "rawlen", "getmetatable", "next"} do op(f, f .. "(x)", (f == "rawlen" or f == "next") and T or I, (f == "rawlen" or f == "next") and V or S) end
op("tostring objects", "tostring(x)", I, V) op("rawequal", "rawequal(x, 5)", I, S) op("rawget", "rawget(x, 'x')", T, V)
op("unpack", "table.unpack(x, 1, 2)", T, V) op("pcall", "pcall(id, x)", I, S) op("xpcall", "xpcall(id, id, x)", I, S)
op("format %d", "string.format('%d', x)", I, "i + 0.0") op("format %s", "string.format('%s', x)", S, I) op("format %.2f", "string.format('%.2f', x)", F, I)
op("format %g", "string.format('%g', x)", F, I) op("string.rep", "string.rep(x, 2)", S, I) op("string.char", "string.char(x % 90 + 32)", I, "i + 0.0")
op("new table", "{x, 2}", I, S) op("new object", "setmetatable({x = x}, V).x", I, S) op("closure", "(function () return x end)()", I, S)
op("and or", "x and x or 5", I, "false") op("nil test", "x == nil", I, S) op("store", "store(t, x)", I, S) op("store field", "store2(t, x)", I, F)
local PATTERNS = {"same", "odd", "other", "leave", "call"}
local L = {  -- statements; '@' is the number of one, '#' the same modulo 97, '$' a and b by turns
  ["if ints and floats"] = "if i % (# + 2) == 0 then $ = i end", ["if"] = "if i == @ then a = a + 1 end",
  ["fields"] = "t.x# = i + t.y#", ["new fields"] = "u.n@ = i", ["items"] = "l[#] = l[# + 1] + i", ["calls"] = "a = a + g(i, @)",
  ["library"] = "a = math.max(a, i, @)", ["methods"] = "o:add(@)", ["elseif"] = "if a == @ then a = i elseif a == -@ then b = i end",
  ["and or"] = "a = i == @ and a or a + 1", ["constructors"] = "do local v = {x = i, y = @} a = a + v.x end", ["strings"] = "s = @ .. 'x'",
  ["closures"] = "if i == -1 then h = function () return a + i end end", ["upvalues"] = "U = U + a", ["globals"] = "G# = i",
  ["loops"] = "for k = 1, 2 do a = a + k end", ["while"] = "while a > 1e9 do a = a - @ end", ["returns"] = "if a == -@ then return a end",
  ["concat"] = "if i == @ then s = s .. i end", ["swaps"] = "a, b = b, a + 1", ["breaks"] = "if a == -@ then break end",
  ["reads"] = "a = a + t.x#", ["store then reads"] = "if i == @ then t.x# = 2 end b = b + t.y#", ["pcalls"] = "a = a + select(2, pcall(g, 1, @))",
  ["locals"] = "do local p, q = i + @, i * @ if p > q then a = p else a = q end end", ["gotos"] = "if i == @ then goto l@ end b = b + 1 ::l@::",
}
if not arg[1] then
  for _, e in ipairs(E) do for _, p in ipairs(PATTERNS) do print("turns", e[1], p) end end
  print("turns", "x+3", "huge")
  local k = {} for n in pairs(L) do k[#k + 1] = n end table.sort(k)
  for _, n in ipairs(k) do print("long", n, "plain") print("long", n, "mixed") end
  return
end
if arg[1] == "long" then
  local s = {"local t, u, l, o, a, b, s = ... local h local function g (x, y) return x + y end for i = 1, 2000 do"}
  for j = 1, tonumber(arg[4]) do s[#s + 1] = L[arg[2]]:gsub("[@#$]", {["$"] = j % 2 == 0 and "a" or "b", ["@"] = j, ["#"] = j % 97}) .. " " end
  s[#s + 1] = arg[3] == "mixed" and "a = a * 0.5 b = b * 0.5 end return a" or "end return a"
  local t, l = {}, {} for j = 0, 98 do t["x" .. j] = j t["y" .. j] = 0.5 l[j] = j end
  for j = 0, 98 do _G["G" .. j] = 0 end U = 0
  s = table.concat(s, "\n")
  assert(load("local U = 0 " .. s))(t, {}, l, {n = 0, add = function (o, k) o.n = o.n + k end}, 0, 0.5, "")
  return
end
local e, pattern, calls = nil, arg[3], tonumber(arg[4])
for _, x in ipairs(E) do if x[1] == arg[2] then e = x end end
local env = ([[
local V = {z = 1, get = function (o) return o.x end}
V.__index = V
for _, k in ipairs{"add", "sub", "mul", "div", "mod", "idiv", "pow", "concat", "call", "len", "unm"} do V["__" .. k] = function (a) return 1 end end
V.__eq = function (a, b) return true end V.__lt = V.__eq V.__le = V.__eq V.__tostring = function (o) return "V" end
local W = {__index = {get = function (o) return o.y end}}
local function id (...) return ... end
local t = {} for i = 1, 8 do t[i] = i end
local function store (t, x) t[1] = x return x end
local function store2 (t, x) t.f = x return x end
PRE
local function op (x) return EXPR end
local function items (odd, all)
  local l = {}
  for i = 1, 400 do if all or odd and i % 8 == 5 then l[i] = OTHER else l[i] = ITEM end end
  return l
end
local function LOOP
]]):gsub("[A-Z][A-Z]+", {EXPR = e[2], ITEM = e[3], OTHER = e[4], PRE = e[5] or "", LOOP = (pattern == "leave" or pattern == "huge") and
  "run (l) local r for i = 1, " .. (pattern == "huge" and "math.huge" or "1000000") .. " do local x = l[i] r = " .. e[2] .. " if i == 20 then break end end return r end"
  or pattern == "call" and "run (l) local r, ok for i = 1, #l do ok, r = pcall(op, l[i]) end return r end"
  or "run (l) local r for i = 1, #l do local x = l[i] r = " .. e[2] .. " end return r end"})
local run, items = assert(load(env .. "return run, items"))()
local fit = items()
for _ = 1, 300 do run(fit) end
local l = pattern == "same" and fit or items(true, pattern == "other")
if not pcall(run, l) then print "error" return end
if pattern == "leave" or pattern == "huge" then calls = calls * 20 end
-- (called from C: each call enters a region anew)
;("x"):rep(calls):gsub("x", function () run(l) end)
