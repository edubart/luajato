-- testes-jit/fuzzgen_pcall.lua SEED: loops that call small functions by 'pcall';
-- at some turns an operand is of another type, and its metamethods look around
-- (traceback, depth of C calls), raise errors, yield, set hooks or change values.
local TOSTR, OPEN, XP = TOSTR, OPEN, XP  -- (set by fuzzgen_tostr.lua, fuzzgen_pret.lua and fuzzgen_xpcall.lua)
local _, R, pick = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local out = {}
local function w (...) out[#out + 1] = table.concat({ ... }) .. "\n" end
w [[
local yield = coroutine.yield
local function show (v) return type(v) == "number" and ("%.10g"):format(v) or (tostring(v):gsub("%f[%w]0[x0]%x%x%x%x+", "ADDR")) end
local function warm (...) return ... end
local depth
function depth (n) local ok, v = pcall(depth, n + 1) return ok and v or n end
local log, up, O, T, F = {}, 1, {x = 1, y = 2}, {1, 2, 3}, {}
local acts = {
  function () log[#log + 1] = debug.traceback("tb", 1) end,
  function () log[#log + 1] = depth(0) end,
  function () error("E" .. depth(0)) end,
  function () error({}) end,
  function () log[#log + 1] = tostring(yield(up)) end,
  function () yield(1) error("Y", 0) end,
  function () local c <close> = setmetatable({}, {__close = function (_, e) log[#log + 1] = show(e) end}) if coroutine.isyieldable() then yield(2) end error("C") end,
  function () local k = 0; debug.sethook(function (e, l) k = k + 1 log[#log + 1] = e .. show(l) if k > 30 then debug.sethook() end end, "crl") end,
  function () collectgarbage() end,
  function () O.x = 0.5 end,
  function () T[2] = 2.5 up = 1.5 end,
  function () F.f = function (...) return select("#", ...), 3 end end,
}
local function try (ok, ...) if ok then return ... end return ok, ... end
local cur = 1
local M = {}
local function act (a, b) acts[cur]() return type(b) == "number" and b or type(a) == "number" and a or 7 end
for _, e in ipairs {"add", "sub", "mul", "unm"} do M["__" .. e] = act end
M.__lt = function (a, b) act(a, b) return true end; M.__le = M.__lt
M.__index = function (t, k) return act(t, k) end
local X = setmetatable({}, M)
local IX = setmetatable({}, {__index = function (_, k) return k + 1 end, __sub = function (a, b) return b * 2 end})
local OB = {}; OB.__index = OB
function OB.get (o, d) return o.x + d end
OB.__add = function (o, d) return o.x + d end
setmetatable(O, OB)
]]
local NF = R(2, 5)
local function atom () return pick { "a", "a", "b", "s", "up", "O.x", "T[1]", "T[2]", "2", "0.5" } end
local function num (d, f)
  local k = R(12)
  if d > 1 or k <= 3 then return atom() end
  if k == 4 then return "O:get(" .. num(d + 1, f) .. ")"
  elseif k == 5 then return "IX[" .. atom() .. "]"
  elseif k == 6 then return "(IX - " .. atom() .. ")"
  elseif k == 7 then return "(O + " .. atom() .. ")"
  elseif k <= 9 and f > 1 then return "(f" .. R(f - 1) .. "(" .. atom() .. ", " .. num(d + 1, f) .. "))"
  elseif k == 10 then return pick { "math.abs", "math.floor", "-" } .. "(" .. atom() .. ")" end
  return "(" .. num(d + 1, f) .. pick { " + ", " - ", " * " } .. num(d + 1, f) .. ")"
end
local function stat (f)
  local k = R(8)
  if k <= 3 then return "  s = " .. num(0, f)
  elseif k == 4 then return "  if " .. atom() .. pick { " < ", " <= " } .. atom() .. " then s = " .. num(1, f) .. " else b = " .. num(1, f) .. " end"
  elseif k == 5 then return "  for k = 1, " .. R(3) .. " do s = s + " .. atom() .. " end"
  elseif k == 6 then return "  if " .. pick { "a", "b" } .. " == " .. R(150, 390) .. " then error(" .. pick { "'e'", "a", "{}", "'e', 2" } .. ") end"
  elseif k == 7 then return "  O." .. pick { "x", "y" } .. " = " .. pick { "1", "a - a", "2" }
  else return "  b = " .. num(1, f) end
end
for f = 1, NF do
  if R(6) == 1 then
    w("local function f", f, " (...) local a, b = ... b = b or 1 local s = select('#', ...) return s + a", pick { ", b", "", ", ..." }, " end")
  else
    w("local function f", f, " (a, b)\n  b = b or 1 local s = 0")
    for _ = 1, R(0, 3) do w(stat(f)) end
    local p = R(f > 1 and f - 1 or 1)
    w("  return ", pick(f == 1 and { "s", "s, a", "s + b, a, b", "nil, s", "" } or
      { "s, b", "s", "a, s", "f" .. p .. "(a, s)", "f" .. p .. "(s, b)", "f" .. p .. "(b, f" .. R(f - 1) .. "(a, s))", "F.f(a, s)", "F.f(b, f" .. p .. "(a))" }), "\nend")
  end
end
w("F.f = f1")
if TOSTR then  -- (fuzzgen_tostr.lua) and three functions that 'tostring' calls
  w "local S = {}"
  for q = 1, 3 do
    w("S[", q, "] = setmetatable({a = 1, b = 2}, {__tostring = function (o)\n  local a, b, s = o.a, o.b, 0")
    for _ = 1, R(0, 3) do w(stat(NF)) end
    w("  return ", pick { "'r' .. s", "'r' .. s", "'r' .. a", "tostring(s)", "('%s;%s'):format(a, s)", "o.name", "b == a and nil or 'x' .. s",
      "s", "'f' .. f" .. NF .. "(a, b)", "f" .. NF .. "(a, 'c')", "tostring(S[" .. q % 3 + 1 .. "])" }, "\nend})")
  end
end
w "local function test (n, x1, x2, x3)\n  local s, m, up1 = 0, 0, 0"
w "  for i = 1, n do"
w("    local a, b = i, i + ", pick { "1", "0.5" })
w("    if i == x1 then a = X elseif i == x2 then b = ", pick { "X", "'7'", "{}", "nil" }, " elseif i == x3 then ",
  pick { "a = 0.5", "F.f = warm", "T[1] = X", "O.x = X", "O.x = nil", "up = X", "a = nil", "a = '5'" }, " elseif i == x3 + 3 then O.x = 1 up = 1 T[1] = 1 end")
for _ = 1, R(2) do
  local f, k = pick { "f" .. NF, "f" .. NF, "f" .. R(NF), "F.f" }, R(5)
  local args = pick { "a, b", "a, b", "a", "b, a", "a, b, 1" }
  if TOSTR then
    local q = "S[" .. R(3) .. "]"
    w("    ", q, ".a = a ", q, ".b = b ", q, ".name = ", pick { "'n' .. i", "'abc'", "i", "a" })
    if k <= 2 then w("    m = tostring(", q, ") s = s + #m")
    elseif k == 3 then w("    do local ok, v = pcall(tostring, ", q, ") if ok then m = v else s = s + 1 end end")
    elseif k == 4 then w("    m = (function (x, y) return tostring(x) end)(", q, ", a) if m == '7' then s = s + i end")
    else w("    s = s + select('#', tostring(", q, ")) tostring(", q, ")") end
  end
  if OPEN then  -- all its results go on: to a return, a call or a table
    local call = "pcall(" .. f .. ", " .. args .. ")"
    local h = R(9)
    if h == 1 then w("    do local ok, v, x = (function (a, b) return ", call, " end)(a, b) if ok then m = v s = s + i else s = s - 1 end if x == m then s = s + 1 end end")
    elseif h == 2 then w("    do local c = select('#', ", call, ") s = s + c end")
    elseif h == 3 then w("    m = select(2, ", call, ")")
    elseif h == 4 then w("    do local t = {", call, "} s = s + #t m = t[2] end")
    elseif h == 5 then w("    m = try(", call, ")")
    elseif h == 6 then w("    m = (function (...) return try(pcall(", f, ", ...)) end)(", args, ")")
    elseif h == 7 then w("    do local ok, v = (function (...) local x = ... if x == b then s = s + 1 end return pcall(", f, ", ...) end)(", args, ") if not ok then m = v end end")
    elseif h == 8 then w("    do local function g (a, b, f) if a == i then s = s + 1 return ", call:gsub("F%.f", "f"), " end return a end local _, v = g(a, b, F.f) m = v end")
    else w("    do local ok, v = pcall(function (...) return ", call, " end, ", args, ") if ok then s = s + 1 end m = v end") end
  end
  if k == 1 then w("    if pcall(", f, ", ", args, ") then s = s + i else s = s - 1 end")
  elseif k == 2 then w("    pcall(", f, ", ", args, ") s = s + i")
  elseif k == 3 then w("    do local ok, v, x, y = pcall(", f, ", ", args, ") if ok then m = v else s = s + 1 end if x == y then s = s + i end end")
  elseif k == 4 then w("    do local ok, v = pcall(function (x, y) up1 = up1 + 1 return x + y, i end, a, b) if ok then s = s + i else m = v end end")
  else w("    do local ok, v = pcall(", f, ", ", args, ") if ok then s = s + i * 2 end m = v end") end
end
w [[
  end
  return s, m, up1
end
local function reset () O.x = 1 O.y = 2 T[1] = 1 T[2] = 2 up = 1 F.f = f1 debug.sethook() warm(warm(warm(warm(warm(1))))) end
local function report (...)
  debug.sethook()
  local t = table.pack(...)
  for i = 1, t.n do t[i] = show(t[i]) end
  print(table.concat(t, " ", 1, t.n), #log, (table.concat(log, ";", 1, math.min(#log, 40)):gsub("%f[%w]0[x0]%x%x%x%x+", "ADDR")), depth(0))
  log = {} reset()
end
]]
w("for r = 1, 5 do\n  local x1, x2, x3 = r * ", R(40, 90), ", r * ", R(40, 90), " + 1, ", R(150, 390))
w("  cur = (r * ", R(3), " + ", R(12), ") % #acts + 1")
w [[
  report(pcall(test, 300, 0, 0, 0))
  report(pcall(test, 400, x1, x2, x3))
  local k, co = 0, coroutine.create(test)
  local x = table.pack(coroutine.resume(co, 400, x1, x2, x3))
  while coroutine.status(co) == "suspended" and k < 900 do k = k + 1; x = table.pack(coroutine.resume(co, k)) end
  report(k, table.unpack(x, 1, x.n))
end]]
out = table.concat(out)
if XP then  -- (fuzzgen_xpcall.lua)
  out = "local H\n" .. out:gsub("%f[%w]pcall(%([fF][%d.]f?), ", "xpcall%1, H, "):gsub("\nlocal cur = 1\n", "%0H = " .. pick {
    "function (m) log[#log + 1] = show(m) return m end", "debug.traceback", "function (m) log[#log + 1] = debug.traceback('h') return {m} end",
    "function (m) error(m) end", "function () return end", "function (m) acts[cur]() return m, 2 end", "function (m) return cur < 5 and tostring(up) or yield(m) end",
  } .. "\n", 1)
end
io.write(out)
