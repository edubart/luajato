-- random programs: small metamethods that use their own operator, so that they are inlined
-- into themselves, with a loop that swaps variables and an instruction in it that stays in
-- tier 1, which sends the loops of both copies by way of the slots.  The inner copy knows
-- that it does not get there (else it would not be inlined).  Few statements: a longer
-- metamethod is not inlined.  And small functions that call themselves: what they do in a
-- first loop lies, for the inlined copy, in the second loop of the outer one
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local ops = {["+"] = "add", ["-"] = "sub", ["*"] = "mul", [".."] = "concat", ["//"] = "idiv", ["|"] = "bor"}
local names = {"+", "-", "*", "..", "//", "|"}
local function var () return pick{"x", "x", "y", "y", "(q or x)"} end
local function statement ()
  local k = R(10)
  if k <= 3 then return pick{"x, y = y, x ", "x, y, q = y, x, y ", "q, x = x, q or x "}
  elseif k <= 6 then return ("%s = %s[%d] "):format(pick{"q", "s", "y"}, var(), R(2))
  elseif k == 7 then return ("s = %s "):format(var())
  elseif k <= 9 then return "q = x[1] s = q[1] "
  else return ("%sn = n + 1 "):format(chance(3) and "if n % 5 == 4 then break end " or "") end
end
w "local n, sum, i, own, u = 0, 0, 0, {}, io.stdout"
w "local a, b, c = {id = 1}, {id = 2}, {id = 3}"
w "for _, t in ipairs{a, b, c} do t[1], t[2] = b, t == b and a or c; setmetatable(t, own) end"
local used = {pick(names), pick(names)}
for _, op in ipairs(used) do
  local t = {}
  for k = 1, pick{1, 1, 2, 3} do t[k] = statement() end
  table.insert(t, R(2), pick{"x, y = y, x ", "x, y = y, x ", "x, y, q = y, x, y "})
  local style = pick{{"m", "false", "if m then q = u.read end "},
    {"m == true", "1", "if not m then q = function () end end "}}
  table.insert(t, R(#t + 1), style[3])
  t = table.concat(t)
  local again = ("if %s then %s = x %s %s end "):format(style[1], pick{"x", "x", "y", "s"}, op, style[2])
  local loop = pick{"for i = 1, 2 do %send ", "for i = 1, 3 do %send ", "for _, v in ipairs(x) do %send ",
    "local i = 0 while i < 2 do i = i + 1 %send ", "local i = 0 repeat i = i + 1 %suntil i > 2 "}:format(t)
  w(("own.__%s = function (x, m) local y, q, s, r = x[%d] %s%s%s return %s end"):format(ops[op], R(2),
    chance(4) and "" or again, loop, chance(9) and again or "", pick{"x", "x", "y", "s or x", "q or y"}))
end
w "local function id (v) return type(v) == 'table' and v.id or type(v) == 'number' and v or 7 end"
for _ = 1, 3 do
  local op = pick(used)
  local e = ("%s %s %s"):format(pick{"a", "b", "(i % 2 == 0 and a or b)"}, op, pick{"true", "true", "true", "(i % 9 > 0)"})
  if chance(3) then e = ("(%s) %s %s"):format(e, pick(used), pick{"true", "false"}) end
  w(("print(pcall(function () for j = 1, %d do i = j; sum = (sum * 3 + id(%s)) %% 100003 end end), sum, n)")
    :format(pick{100, 500, 3000}, e))
end
for _ = 1, 2 do
  local t = {pick{"x = y ", "x = y ", "x = i "}, "f() ", pick{"s = s + x ", "s = s + x - y "},
    pick{"x = 100 ", "x, y = y, x ", "y = x + 1 ", "x = i + y "}, "f() "}
  for _ = 1, R(3) - 1 do              -- (not in this order, or one less)
    local x = table.remove(t, R(#t))
    if chance(2) then table.insert(t, R(#t + 1), x) end
  end
  w "do local text = [[local f, s = nil, 0 f = function (b, x)"
  w(pick{"while b do b = function () end b = false end", "while b do b = io.stdout.read b = nil end",
    "if b then for i = 1, 2 do b = function () end end end", "repeat if b then b = function () end end until true"})
  w("local y = x if x then " .. pick{"for i = 1, 3 do %send", "for i = 1, 2 do %send",
    "local i = 0 while i < 3 do i = i + 1 %send"}:format(table.concat(t)) .. " end end")
  w(("for _ = 1, ... do f(true, nil) end for k = 1, %d do f(%s, k) end return s]]"):format(
    pick{20, 300}, pick{"true", "true", "k % 2 == 0"}))
  w "for calls = 0, 9 do print(calls, load(text)(calls)) end end"  -- (it is compiled in another one)
end
finish()
