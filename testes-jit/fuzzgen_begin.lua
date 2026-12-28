-- random programs: small functions of nested loops of all kinds that begin at any instruction:
-- right behind tests, library calls whose result is copied and tested, and other loops.  Each
-- function runs with all values of three conditions; 'z' counts the turns of its loops down
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local n = 0                          -- for new names
local inlined                        -- calls the inlined function 'H'?
local function var () return pick{"a", "b", "v"} end
local function value ()
  return pick{"0", "1", "nil", "false", "true", "'7'", "'ab'", "x", "s", "n", "2.5", "{}", var(), var()}
end
local function test ()
  local v = pick{var(), var(), "x", "s", "n"}
  return pick{"tonumber(V)", "string.find(s, 'b')", "string.match(s, 'a')", "next(t)", "next(o)", "math.tointeger(n)",
    "type(V) == 'number'", "math.type(x) == 'integer'", "rawequal(V, " .. value() .. ")", "rawget(o, 'k')", "getmetatable(t)",
    "string.byte(s, 2) == 98", "o.k", "t[1]", "t[n]", "V == " .. value(), "V ~= nil", "n < " .. R(3, 9), "c", "d", "e", "V",
    inlined and "H(V)" or "not V"}:gsub("V", v)
end
local function cond ()
  return pick{"%s", "%s", "%s", "not (%s)", "%s and %s", "%s or %s"}:gsub("%%s", test)
end
local count = " if y then n = n + 1 else n = n + 100 end "
local stat
local function block (deep, loop)
  local t = {}
  for i = 1, R(2) do t[i] = stat(deep + 1, loop) end
  return table.concat(t, " ")
end
function stat (deep, loop)
  local c = deep < 4 and R(20) or R(6)
  if c <= 2 then return var() .. " = " .. value()
  elseif c == 3 then return pick{"a, b = b, a", "o.k = " .. value(), "t[1] = " .. value(), "n = n + 1"}
  elseif c == 4 then return ("%s = %s"):format(var(), test())
  elseif c == 5 then return ("%s = %s or %s"):format(var(), test():gsub("^.* .*$", "(%0)"), value())
  elseif c == 6 then return ("if %s then %s end"):format(cond(), loop and chance(2) and "break" or "n = n + 1")
  elseif c <= 9 then return ("if %s then %s else %s end"):format(cond(), block(deep, loop), block(deep, loop))
  elseif c <= 11 then return ("while %s do z = z - 1 if z < 0 then break end %s end"):format(cond(), block(deep, true))
  elseif c <= 13 then
    return ("repeat %s%s z = z - 1 until z < 0 or %s"):format(chance(2) and "local y = " .. var() .. count or "", block(deep, true), cond())
  elseif c == 14 then return ("for i = %d, %s do %s %s = i end"):format(R(0, 2), pick{"3", "n & 3", "2"}, block(deep, true), var())
  elseif c == 15 then return ("for _, y in %s do z = z - 1 if z < 0 then break end %s end"):format(pick{"ipairs(t)", "next, t"}, block(deep, true)) end
  n = n + 1
  local k = n
  if c <= 17 then
    return ("::L%d:: %s %s z = z - 1 if z > 0 and (%s) then goto L%d end"):format(k, chance(2) and "do local y = " .. var() .. count .. "end" or "",
      block(deep), cond(), k)
  end
  -- a result, copies of it, and a loop that begins with one more
  local r, q = "r" .. k, "q" .. k
  local from = pick{r, q}
  return ("do local %s = %s local %s = %s "):format(r, test(), q, pick{r, r, "n"}) .. (chance(2) and
    ("repeat local y = %s%s z = z - 1 %s = %s until z < 0 or %s end"):format(from, count, r, value(), cond()) or
    ("while %s do z = z - 1 if z < 0 then break end %s = %s end end"):format(from, r, value()))
end
w "local function show (v) if type(v) == 'table' then return '{' .. #v .. '}' end return tostring(v) end"
for f = 1, 3 do
  inlined = chance(2)
  w(("local function H (p) %s end"):format(pick{"return p", "if tonumber(p) then return p end return nil",
    "while p == 0 do p = p + 1 end return p", "for i = 1, 2 do if p == i then return i end end", "local q = p repeat q = not q until q return p"}))
  w(("local function f%d (c, d, e, x, s, n, t, o, z)"):format(f))
  w(("local a, b, v = %s, %s, x"):format(pick{"nil", "0", "false", "x"}, pick{"nil", "1", "'7'", "s"}))
  for _ = 1, R(2, 5) do w(stat(0)) end
  w "return a, b, v, n, z, t, o.k end"
  w(("for r = 1, %d do for q = 0, 7 do"):format(pick{40, 120, 300}))
  w(("local ok, a, b, v, n, z, t, k = pcall(f%d, q & 1 == 0, q & 2 == 0, q & 4 == 0, %s, %s, %d, {%s}, {k = %s}, %d)"):format(f,
    pick{"q & 1", "'5'", "nil", "q % 3 == 0 and 1 or nil", "2.5"}, pick{"'ab'", "'xyz'", "q & 2 == 0 and 'ab' or 'c'"}, R(0, 4),
    pick{"", "1", "5, 6", "'a', 1, 2"}, pick{"nil", "1", "false"}, pick{8, 20, 60}))
  w "if r % 13 == 1 then print(r, q, ok, show(a), show(b), show(v), n, z, show(t), show(k)) end end end"
end
finish()
