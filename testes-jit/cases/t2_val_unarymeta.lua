-- '-x', '~x', '#x' and '..' whose metamethod is a Lua function are calls of it, inlined
-- (ljit_v_lower.c, 'vmetacall'); math.ult, and math.tointeger of floats
local mt = {}
local function N (v) return setmetatable({ v = v }, mt) end
local function val (x) return type(x) == "table" and x.v or x end
mt.__unm = function (x, y) assert(rawequal(x, y)); return N(-x.v) end
mt.__bnot = function (x, y) assert(rawequal(x, y)); return N(~x.v) end
mt.__len = function (x) if x.v == 77 then error("len") end return x.v % 10 end
mt.__concat = function (x, y) if val(y) == 77 then error("cat") end return N(val(x) .. "," .. val(y)) end
local function un (o, n) local s = 0 for i = 1, n do s = s + (-o).v + (~o).v + #o end return s end
local function new (n) local s = 0 for i = 1, n do local o = N(i); s = s + (-o).v * (~o).v + #o end return s end
local function nolen (n) local s, o = 0, setmetatable({ 1, 2, 3 }, {}) for i = 1, n do s = s + #o + #{ i } end return s end
local function cat (a, b, n) local r for i = 1, n do r = a .. b end return val(r) end
local function cats (o, n) local s = 0 for i = 1, n do s = s + #(o .. i).v + #(i .. o).v + #("a" .. o).v + #(o .. "b").v + #(o .. o).v end return s end
local function cat3 (o, n) local r for i = 1, n do r = "x" .. o .. i end return r.v end
local function tail (o) return ((o .. "z") .. (-o)) end
for r = 1, 12 do
  print(un(N(r), 40), new(40), nolen(40), cat(N(1), "s", 40), cat("s", N(2), 40), cat(3, N(2), 40), cat(N(2), 4.5, 40))
  print(cats(N(r), 30), cat3(N(r), 30), tail(N(5)).v, cat("a", "b", 40), cat(1, 2, 40))
  print(pcall(un, N(77), 5), pcall(cat, "x", N(77), 5), pcall(cat, N(1), 77, 5))
  print(pcall(un, setmetatable({ v = 1 }, {}), 3)); print(pcall(cat, {}, "x", 3)); print(pcall(cat, "x", nil, 3))
end
-- C functions, wrong operands, and a metamethod that strings get later
local cm = { __len = rawlen, __unm = rawlen, __concat = function (...) return select("#", ...) end }
local c = setmetatable({ 1, 2, 3 }, cm)
local function cfn (n) local s = 0 for i = 1, n do s = s + #c + -c + (c .. "x") + ("x" .. c) end return s end
for r = 1, 5 do print(cfn(50)) end
local function trace (o, n) for i = 1, n do local r = "x" .. o end end
mt.__concat = function (x, y) if y.v == 0 then error(debug.traceback("t", 1), 0) end y.v = y.v - 1 return y end
print((select(2, pcall(trace, N(200), 400)):gsub("\n.*pcall.*", "")))
-- regions left inside of the metamethod: the interpreter ends the '..'
mt.__concat = function (x, y) local l = y.v; local v = l[l.k]; l.k = l.k % #l + 1; if v then return v + 1 end return x end
local function flips (l, n) local o, s = N(l), 0 for i = 1, n do local a, b, r = i, i + 1, i .. o; s = s + r * 2 + math.min(a, b, i, a + b, s) - b end return s end
for r = 1, 10 do print(flips({ k = 1, 1, 2, 3, 4, 5, 6, 7, 8, 9.5, 10, false, "12" }, 100)) end
mt.__concat = function (x, y) return "mine" end
local function strs (o, n) local r for i = 1, n do r = "x" .. o end return r end
for r = 1, 5 do print(strs(N(1), 50)) end
getmetatable("").__concat = function (x, y) return "strings'" end
for r = 1, 5 do print(strs(N(1), 50), "a" .. 1) end
getmetatable("").__concat = nil
for r = 1, 5 do print(strs(N(1), 50)) end

local v = { 0, 1, -1, 2, math.maxinteger, math.mininteger, 1 << 31, -(1 << 31) }
local function ult (n) local s = "" for i = 1, n do for j = 1, n do s = s .. (math.ult(v[i], v[j]) and 1 or 0) end end return s end
local function ultk (n) local s = 0 for i = -n, n do if math.ult(i, 5) then s = s + 1 end if not math.ult(-3, i) then s = s + 100 end if math.ult(i, i) then s = s + 1e6 end end return s end
local f = { 1.0, 1.5, 0.0, -0.0, 1e300, -1e300, 2.0^63, -2.0^63, 2.0^53, 1 / 0, -1 / 0, 0 / 0, 7, "8", "x", "3.0" }
local function toint (a, n) local s = "" for i = 1, n do local x = math.tointeger(f[i]); s = s .. tostring(x) .. " " if math.tointeger(f[i]) then s = s .. "y" end end return s end
local function quart (n) local s, k = 0, 0 for i = 1, n do local x = math.tointeger(i * 0.25) if x then s = s + x else k = k + 1 end end return s, k end
local function isint (n) local k = 0 for i = 1, n do if math.tointeger(i / 2) then k = k + 1 end if not math.tointeger(i / 3) then k = k + 1000 end end return k end
for r = 1, 12 do print(ult(8), ultk(20), toint(f, 12), toint(f, 16), quart(50), isint(50)) end
print(pcall(math.ult, 1, 1.5), pcall(math.ult, 1.0, 2), pcall(math.tointeger))
