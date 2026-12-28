-- random programs: small functions of one operation, called at several places of a loop with
-- operands of other kinds: what one place has taught about the instruction must be right for the
-- others, too.  In phases, so that a new kind comes late
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
w [[
local class = {__index = {a = 7, b = 1.5}}
local byfn = {__index = function (t, k) return k == 2 and k or nil end}
local ops = {__len = function () return 3 end, __concat = function () return "cc" end,
  __eq = function () return true end, __call = function (_, x) return x end,
  __add = function () return 0.5 end, __lt = function () return true end,
  __index = function () return nil end}
local key = {}
local none = {1, 2, 3, 4}; for i = 1, 4 do none[i] = nil end
local function objs (new) local t = {} for i = 1, 6 do t[i] = new(i) end return t end
local tabs = {
  objs(function (i) return {a = i} end), objs(function (i) return {z = 1, a = i + 0.5, [key] = i} end),
  objs(function () return setmetatable({z = 1}, class) end), objs(function () return {z = 1} end),
  objs(function (i) return i % 2 == 0 and {a = i} or setmetatable({z = 1, y = 2}, class) end),
  objs(function () return none end), objs(function (i) return {i, i + 0.5, "s", false, a = "t"} end),
  objs(function (i) return {i, i, i, i} end), objs(function (i) return {i + 0.5, 1.5, 2.5} end),
  objs(function () return setmetatable({}, byfn) end), objs(function (i) return setmetatable({i}, ops) end),
  objs(function (i) return i > 1 and setmetatable({z = 1, y = 2}, class) or {a = 1} end)}
local same = tabs[11][1]
local vals = {objs(function (i) return i end), objs(function (i) return i + 0.5 end),
  objs(function (i) return "s" .. i end), objs(function (i) return i % 3 end), tabs[11],
  objs(function (i) return i % 2 == 0 and i or i * 0.5 end), objs(function () return same end)}
local function show (v) return type(v) == "table" and "T" or type(v) == "function" and "F" or tostring(v) end
local gives = coroutine.wrap(function (t, i) while true do t, i = coroutine.yield(t[i]) end end)
]]
local function tab () return ("tabs[%d]"):format(chance(2) and pick{3, 5, 6, 12} or R(12)) end
local function val () return ("vals[%d]"):format(R(7)) end
local keys = {"'a'", "'b'", "'z'", "1", "2", "9", "i % 4 + 1", "i % 6 + 0.0", "1.5", "key", "i", "true"}
local kinds = {
  {"return x[y]", tab, function () return pick(keys) end},
  {"return x[y]", tab, function () return pick(keys) end},
  {"local v = x[y]; if v == nil then return 'nil' end; return v", tab, function () return pick(keys) end},
  {"x[y] = z; return x[y]", function () return pick{"{}", "{1, 2, a = 1}", "setmetatable({}, class)", "{1.5, 2}"} end,
   function () return pick(keys) end},
  {"return x == y", function () return pick{val, tab}() end, function () return pick{"1", "2.0", "'s2'", "same", "nil"} end},
  {"return #x", function () return pick{"'abc'", "{i, i}", "same", "vals[3]"} end},
  {"return x .. y", val, function () return pick{"'x'", "2", "0.5"} end, "ops"},
  {"return x + y", val, function () return pick{"1", "0.5", "i"} end, "num"},
  {"return x(y)", function () return pick{"math.abs", "same", "math.type", "function (v) return v end", "tostring"} end,
   function () return pick{"i", "1.5", "-i"} end},
  {"return x < y and 1 or 2", val, function () return pick{"3", "2.5"} end, "num"},
  {"if x then return x end; return y", function () return pick{val(), "nil", "false", "i > 9", "tabs[4]"} end, function () return "i" end},
}
local n = R(1, 2)
w "local acc, count = 0, 0"
w "local function use (v) if v == nil then count = count + 1 end if v then count = count + 3 end if math.type(v) then acc = acc + v end end"
for f = 1, n do
  local kind = pick(kinds)
  w(("local function f%d (x, y, z) %s end"):format(f, kind[1]))
  local calls = {}
  for c = 1, R(2, 4) do
    local x, y = kind[2](), kind[3] and kind[3]() or "nil"
    if kind[4] == "num" then x = pick{"vals[1]", "vals[2]", "vals[6]", "vals[4]"}; if chance(3) then x = "tabs[11]"; if kind[1]:find "<" then y = "same" end end end
    if kind[2] == tab and chance(2) then x = "t" end  -- (another one in each phase)
    if x == "t" or x:find "^%a+%[%d+%]$" then
      x = pick{"%s[i %% 6 + 1]", "%s[i %% 6 + 1]", "gives(%s, i %% 6 + 1)", "%s[1]"}:format(x)
    end
    local s = ("  local v%d = f%d(%s, %s, %s) "):format(c, f, x, y, pick{"i", "0.5", "nil", "'q'"})
    s = s .. pick{"use(v%d)", "if v%d == nil then count = count + 1 end if v%d then count = count + 2 end", "use(v%d)"}:gsub("%%d", c)
    if chance(2) then s = ("  if i >= from%s then%s end"):format(pick{"", " and i % 3 == 0", " and i % 2 == 1"}, s) end
    calls[c] = s
  end
  w(("local function run%d (n, from, t)\n  for i = 1, n do\n%s\n  end\nend"):format(f, table.concat(calls, "\n")))
end
w(("local N = %d"):format(pick{60, 200, 700}))
for _ = 1, R(3, 6) do
  local f = R(n)
  w(("for r = 1, %d do run%d(N, %s, %s) end print(count, show(acc))"):format(pick{2, 5}, f, pick{"1", "1e9", "1e9", "50"}, tab()))
end
w(("for f, run in ipairs{%s} do for r = 1, 4 do run(N, 1, tabs[r * 3]) print(f, count, show(acc)) end end"):format(
  n == 1 and "run1" or "run1, run2"))
finish()
