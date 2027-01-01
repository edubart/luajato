-- every operator and library function that programs use in loops, with every kind of value: 150
-- small loops, each with one or two operations on 'x' and 'y' or constants.  A loop first meets
-- values that fit, then one of another kind at a time (numbers at the edges, NaN, strings that are
-- numbers or not, nil, tables with and without metamethods, functions), then fitting ones again.
-- Prints a line for each loop, with a hash of all results, their types, bits and error messages.
-- For fuzz.sh --gen operands.  usage: lua fuzzgen_operands.lua SEED [LOOPS]
local seed, R, pick, w, finish, chance, percent = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local LOOPS = tonumber(arg[2]) or 150
if LOOPS == 40 then LOOPS = 150 end  -- (what fuzz.sh passes to all generators)
w [[
local function id (...) return ... end
local function same (x) return x end
local function swap (a, b) return b, a end
local function fails (m) error(m, 0) end
local names, mts = {}, {}
local function named (n, v) names[v] = n return v end
local mm = {__index = function (t, k) return k end, __newindex = function (t, k, v) rawset(t, 1, v) end,
  __call = function (t, ...) return "call", ... end, __len = function () return 7.5 end,
  __unm = function () return "unm" end, __bnot = function () return "bnot" end,
  __eq = function () return 1 end, __lt = function () return nil end, __le = function () return "le" end,
  __concat = function (a, b) return type(a) .. "+" .. type(b) end, __name = "MM",
  __tostring = function () return "a table" end}
for _, op in ipairs{"add", "sub", "mul", "div", "idiv", "mod", "pow", "band", "bor", "bxor", "shl", "shr"} do
  mm["__" .. op] = function (a, b) return op .. (math.type(a) or type(a)) .. (math.type(b) or type(b)) end
end
local bad = {__index = function (t, k) fails "index" end, __tostring = function () return 1 end, __metatable = "locked",
  __eq = function () fails "eq" end, __add = function () fails "add" end, __name = 5}
local tab, obj = named("tab", {10, 20.5, "30", k = 1}), named("obj", setmetatable({}, mm))
local obj2, odd = named("obj2", setmetatable({1, 2}, mm)), named("odd", setmetatable({5}, bad))
local kid = named("kid", setmetatable({7}, {__index = tab, __newindex = tab}))
named("id", id); named("same", same); named("swap", swap); named("fails", fails); named("floor", math.floor); named("len", string.len)
named("mm", mm); named("smt", getmetatable ""); named("out", io.stdout)
local long = ("long string "):rep(9)
local K = {  -- the kinds of values
  int = {1, 2, 3, 5, 4, 8, 7, 0, -1, 12}, pos = {1, 2, 3, 5, 4, 8, 7, 12}, flt = {1.5, 2.25, -0.5, 3.0, 8.0, 1e10, 0.1, 100.25},
  str = {"abc", "b", "", "hello world", "k", "%d", "x=1", "k2"}, num = {"10", "0x10", " 5 ", "1e1", "2.0", "-3"},
  tab = {tab, {1, 2, 3}, {4, 5.5}, {}}, obj = {obj, obj2}, lfun = {same, id, swap}, fun = {same, id, swap, math.floor, string.len}, bool = {true, false},
}
local odds = {0, 1, -1, 2, 63, 64, -64, 1 << 31, 1 << 53, (1 << 53) + 1, math.maxinteger, math.mininteger, math.mininteger + 1,
  0.0, -0.0, 0.5, 1.0, 2.0, -1.0, 2.0^31, 2.0^53, 2.0^63, -2.0^63, 1e300, 5e-324, 1/0, -1/0, 0/0, "", "a", "10", "0x10", "1e1", " 7 ",
  "9223372036854775808", "nan", "a\0b", "n\0", long, long .. "2", true, false, "nil", tab, obj, obj2, odd, kid, id, same, swap, fails,
  math.floor, string.len, io.stdout}
local H
local function mix (v)
  local s
  if math.type(v) == "float" then s = v ~= v and "nan" or ("%a"):format(v)
  elseif names[v] then s = names[v]
  else s = type(v) .. tostring(v):gsub("0x%x%x%x%x%x+", "PTR"):gsub("[ (]00%x%x%x%x%x+", "PTR") end
  for i = 1, #s do H = (H * 31 + s:byte(i)) & 0xffffffffffff end
end
local function run (name, kx, ky, f)
  local out = {}
  H = 0
  local function call (xs, ys)
    for i = 1, 90 do out[i] = nil end
    local ok, n, e = pcall(f, xs, ys, out)
    mix(ok) mix(n) mix(e)
    for i = 1, 90 do local v = out[i]
      if type(v) == "table" and not names[v] then mix(#v) mix(v[1]) mix(v[2]) mix(v[3]) mix(rawget(v, "k")) else mix(v) end end
    tab[1], tab[2], tab[3], tab.k, tab[4], tab[1.5], tab[true] = 10, 20.5, "30", 1
    for _, o in ipairs{obj, obj2} do o[1] = nil o[2] = nil end obj2[1] = 1 obj2[2] = 2
  end
  local one = math.random(3)  -- 1: the fitting ones are all the same (functions are inlined then)
  local function list (k, n)
    local t, l = {}, K[k]
    for i = 1, n do t[i] = l[one == 1 and 1 or math.random(#l)] end
    return t
  end
  for c = 1, 9 do call(list(kx, 40), list(ky, 40)) end  -- (enough for both tiers at LUA_JIT_THRESHOLD=64)
  for c = 1, 14 do
    local xs, ys, at, v = list(kx, 9), list(ky, 9), math.random(7), odds[math.random(#odds)]
    if v == "nil" then v = nil end
    if math.random(2) == 1 then xs[at] = v else ys[at] = v end
    if xs[at] == nil then xs[at] = false end  -- ('nil' comes by 'or nil' below)
    call(xs, ys)
  end
  call(list(kx, 40), list(ky, 40))
  print(name, H)
end
math.randomseed(42)]]
if chance(6) then  -- types that have no metatable otherwise
  w(pick{"debug.setmetatable(0, {__index = math, __call = function (a, b) return b end, __len = function () return 3 end})",
         "debug.setmetatable(nil, {__index = function (_, k) return k end, __add = function (a, b) return 'nil+' end})",
         "debug.setmetatable(true, {__concat = function () return 'bool' end, __lt = function () return true end, __unm = function () return 5 end})",
         "debug.setmetatable(print, {__index = {k = 5}, __add = function () return 'f+' end})"})
end
local consts = {"0", "1", "2", "3", "-1", "10", "64", "0.0", "-0.0", "0.5", "1.0", "2.0", "-1.0", "1.5", "math.maxinteger", "math.mininteger",
  "0x20000000000001", "1e300", "'1'", "'10'", "'a'"}
local ints = {"0", "1", "2", "3", "-1", "10", "64", "2.0", "-0.0", "math.maxinteger", "math.mininteger", "'1'"}
local arith = {"+", "-", "*", "/", "//", "%", "^"}
local bits = {"&", "|", "~", "<<", ">>"}
local comps = {"==", "~=", "<", "<=", ">", ">="}
local function numk () return pick{"int", "int", "flt", "flt", "num"} end
-- an expression, and the kinds of 'x' and 'y' that fit
local lib1 = {  -- functions of one argument (the kind that fits)
  num = {"math.floor", "math.ceil", "math.abs", "math.sqrt", "math.sin", "math.exp", "math.log", "math.tointeger", "math.deg", "math.rad",
         "math.type", "tostring", "tonumber", "type", "math.modf", "math.frexp", "string.char"},
  str = {"string.len", "string.upper", "string.lower", "string.reverse", "string.byte", "tonumber", "tostring", "type", "utf8.len", "rawlen"},
  tab = {"rawlen", "next", "ipairs", "table.unpack", "table.concat", "getmetatable", "type", "pairs", "table.pack"},
}
local lib2 = {  -- of two: kinds of 'x' and 'y'
  {"math.max", "num", "num"}, {"math.min", "num", "num"}, {"math.fmod", "num", "num"}, {"math.ult", "int", "int"}, {"math.log", "num", "num"},
  {"string.sub", "str", "int"}, {"string.byte", "str", "int"}, {"string.find", "str", "str"}, {"string.match", "str", "str"},
  {"string.rep", "str", "small"}, {"rawequal", "any", "any"}, {"rawget", "tab", "int"}, {"select", "pos", "any"}, {"setmetatable", "new", "tab"},
  {"table.concat", "tab", "str"}, {"table.unpack", "tab", "int"}, {"table.insert", "new", "any"}, {"table.remove", "new", "int"},
  {"tonumber", "num", "small"}, {"next", "tab", "int"}, {"assert", "any", "any"}, {"utf8.char", "pos", "pos"},
  {"string.format", "str", "any"}, {"string.gsub", "str", "str"}, {"getmetatable", "any", "any"}}
local formats = {"%d", "%5d", "%x", "%X", "%s", "%q", "%g", "%.3f", "%5.1f", "%e", "%a", "%c", "%i", "%o", "%10s", "%-5s|", "%%", "%.20s"}
local function kind (k)
  if k == "num" then return numk() elseif k == "any" then return pick{"int", "flt", "str", "tab", "obj", "fun", "bool"} end
  return k
end
local function expr ()
  local r = R(100)
  if r <= 24 then
    local op, a = pick(arith), R(4)
    local k = consts[R(#consts - (chance(9) and 0 or 1))]
    local div = op == "//" or op == "%"  -- (not by an integer 0)
    if a == 1 then return ("x %s y"):format(op), numk(), div and pick{"pos", "flt"} or numk() end
    if a == 2 then return ("%s %s x"):format(k, op), div and pick{"pos", "flt"} or numk(), "int" end
    return ("x %s %s"):format(op, div and k == "0" and "7" or k), numk(), "int"
  elseif r <= 32 then
    local op, k = pick(bits), pick{"int", "int", "num"}
    if chance(3) then return ("x %s y"):format(op), k, "int" end
    if chance(4) then return ("%s %s x"):format(pick(ints), op), k, "int" end
    return ("x %s %s"):format(op, pick(ints)), k, "int"
  elseif r <= 42 then
    local op = pick(comps)
    local order = op:find "[<>]"
    local k = order and pick{"int", "flt", "str"} or kind "any"
    if R(2) == 1 then return ("x %s y"):format(op), k, k end
    if chance(4) then return ("%s %s x"):format(consts[R(#consts - 3)], op), pick{"int", "flt"}, "int" end
    if order then
      if chance(4) then return ("x %s 'k'"):format(op), "str", "int" end
      return ("x %s %s"):format(op, consts[R(#consts - 3)]), pick{"int", "flt"}, "int"
    end
    return ("x %s %s"):format(op, pick{pick(consts), "nil", "'k'", "true"}), pick{"int", "flt", "str"}, "int"
  elseif r <= 48 then return pick{"x .. y", "x .. 'k'", "1 .. x", "x .. y .. x", "x .. 1.5", "-1 .. x .. ''"}, pick{"str", "str", "int", "flt"}, pick{"str", "int"}
  elseif r <= 53 then
    local e = pick{"-x", "~x", "#x", "not x", "- -x", "not not x", "x and y", "x or y", "(x or nil) == nil"}
    return e, e == "#x" and pick{"str", "tab"} or e == "~x" and "int" or numk(), "int"
  elseif r <= 64 then
    return pick{"x[y]", "x[y]", "x.k", "x[1]", "x[2]", "x[1.0]", "x[1.5]", "x[true]", "x[y + 1]", "x['30']", "(x or nil).k", "x.n", "(x or nil)[y]"}, pick{"tab", "tab", "obj"}, pick{"int", "int", "flt"}
  elseif r <= 69 then
    return pick{"x(y)", "x(y, 1, 2)", "x()", "(x or nil)(y)"}, pick{"lfun", "lfun", "fun", "obj"}, "any"
  elseif r <= 72 then
    return pick{"x:len()", "x:sub(y)", "x:byte(y)", "x:upper()", "x:rep(2)", "x:find(y)", "x:format(y)", "x:reverse()"}, "str", "int"
  elseif r <= 84 then
    local k = pick{"num", "num", "str", "tab"}
    local f = pick(lib1[k])
    return f .. pick{"(x)", "(x)", "(x)", "(x)", "(x, nil)", "((x or nil))", "(id(x))", "(x, y, 1)", chance(4) and "()" or "(x)"}, f == "string.char" and "pos" or kind(k), "int"
  elseif r <= 88 then
    local f = pick(formats)
    return ("string.format(%q, x)"):format(f), f:find "[dxXciou]" and "int" or f:find "[sq%%]" and pick{"int", "flt", "str"} or numk(), "int"
  elseif r <= 92 then
    return pick{"pcall(x, y)", "pcall(x, y, 1)", "xpcall(id, x, y)", "xpcall(x, id, y)", "xpcall(fails, x, y)", "xpcall(id, x, 1)", "xpcall(x, x)", "pcall(x)", "xpcall(same, x, y)", "xpcall(same, x, 1)",
      "xpcall(x, same, y)", "pcall(same, x)", "x(y)"}, "fun", "int"
  elseif r <= 94 then
    local e = pick{
      {"string.sub(x, y, 3)", "str"}, {"x:sub(1, y)", "str"}, {"x:sub(y, y)", "str"}, {"x:byte(1, y)", "str"}, {"x:sub(1, 1) == 'a'", "str"},
      {"x:sub(y, y) == 'b'", "str"}, {"math.max(x, y, 2)", "int"}, {"math.min(1.5, x, y)", "flt"}, {"select('#', x, y)", "any"},
      {"select(x, y, 1, 2)", "pos"}, {"select(-1, x, y)", "any"}, {"table.unpack(x, 1, 2)", "tab"}, {"table.unpack({x, y})", "any"},
      {"string.find(x, y, 1, true)", "str", "str"}, {"tostring(x) .. tostring(y)", "any"}}
    return e[1], kind(e[2]), e[3] or "int"
  end
  local f = pick(lib2)
  local kx, ky = kind(f[2]), kind(f[3])
  local x, y = "x", "y"
  if kx == "new" then kx, x = "int", "{x, 2, 3}" end
  if ky == "small" then ky, y = "int", pick{"2", "3", "10", "(y == 1 and 16 or y == 2 and 0 or y == 3 and 2.5 or 4)"} end
  if chance(4) and f[1] ~= "string.rep" then y = pick(consts) end
  return f[1] .. pick{"(%s, %s)", "(%s, %s)", "(%s, %s)", "(%s, (%s or nil))", "(%s, id(%s))", "(%s, %s, nil)"}:format(x, y), kx, ky
end
local function use (e)  -- what becomes of its result (or results); 'n' counts what is in 'out'
  local number = e:find "^[%w%-'.]+ [%+%-%*/%%^]" or e:find "^math%.[^tu]"  -- (what fits gives a number then)
  local e = chance(4) and pick(number and {"(E) | 0", "(E) + 1", "(E) * 0.5", "-(E)", "(E) .. ''", "(E) // 1", "(E or 0) < 2"} or
    {"not (E)", "(E) == x", "(E) ~= nil", "(E) and y", "(E) or 1"}):gsub("E", (e:gsub("%%", "%%%%"))) or e
  return (pick{
    "last = E", "last = E", "last = E", "last = g(x, y)", "local r = E n = n + 1 out[n] = r", "local r = E n = n + 1 out[n] = r", "n = n + 1 out[n] = E", "local r, q, p = E n = n + 3 out[n-2] = r out[n-1] = q out[n] = p",
    "if E then n = n + 1 else n = n + 2 end", "if not (E) then n = n + 1 end out[n+1] = n", "local r = g(x, y) n = n + 1 out[n] = r",
    "local r, q = g(x, y) n = n + 2 out[n-1] = r out[n] = q", "local r, q = pcall(g, x, y) n = n + 2 out[n-1] = r out[n] = q",
    "local r, q = pcall(g, x, y) n = n + 2 out[n-1] = r out[n] = q", "local r, q = pcall(g, x, y) n = n + 2 out[n-1] = r out[n] = q",
    "n = n + 1 out[n] = {E}", "n = n + 1 out[n] = last last = E", "local _ = E n = n + 1", "n = n + 1 out[n] = select('#', E)",
    "local r = E local q = E n = n + 1 out[n] = r == q or r"}:gsub("E", (e:gsub("%%", "%%%%"))))
end
local taken = {["%"] = "%%"}
for i = 1, LOOPS do
  local e, kx, ky = expr()
  if ky == "any" then ky = "int" end
  local s = use(e)
  if chance(4) then  -- another operation on the same values
    local e2, k2, l2
    repeat e2, k2, l2 = expr() until (k2 == kx or kx == "pos" and k2 == "int") and (l2 == ky or l2 == "any" or l2 == "int" and ky == "pos")
    s = e2:find "rep" and s or s .. "\n    " .. use(e2)
  end
  s = s:gsub("g%(x, y%)", "g" .. "(x, y)")
  -- where 'x' and 'y' come from: items, or what stays the same in an inner loop (parameters, upvalues, fields)
  local from = R(5)
  w(("do local function g (x, y) return %s end"):format(e))
  if from <= 2 then
    w(("run(%q, %q, %q, function (xs, ys, out)\n  local n, last = 0\n  for i = 1, #xs do\n    local x, y = xs[i], ys[i]\n    if n > 20 then n = 0 end\n    %s\n  end\n  out[n + 1] = last\n  return n\nend) end"):format(e, kx, ky, s))
  else
    w(from == 4 and "local ux, uy" or "local box = {}")
    w(("local function h (%sout, n)\n  local last\n  for j = 1, %d do\n    %s\n    %s\n  end\n  out[n + 1] = last\n  return n + 1\nend"):format(
      from == 3 and "x, y, " or "", pick{1, 3, 4, 20}, from == 4 and "local x, y = ux, uy" or from == 5 and "local x, y = box.x, box.y" or "", s))
    w(("run(%q, %q, %q, function (xs, ys, out)\n  local n = 0\n  for i = 1, #xs do\n    if n > 20 then n = 0 end\n    %s\n  end\n  return n\nend) end"):format(e, kx, ky,
      from == 3 and "n = h(xs[i], ys[i], out, n)" or from == 4 and "ux, uy = xs[i], ys[i] n = h(out, n)" or "box.x, box.y = xs[i], ys[i] n = h(out, n)"))
  end
end
finish()
