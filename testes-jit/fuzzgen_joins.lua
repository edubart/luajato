-- random programs: small functions whose variables are nil or one of a few constants, over many
-- places where ways meet: a constant that comes from one way must not be taken for what the
-- other one had; or what is read somewhere and may not be there.  Each function runs with all
-- values of its three conditions, and with that there or not
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local consts, vars, one
local reads = {"o.v", "o.v", "o.w", "o[1]", "s:byte(b)", "s:find('b', 1, true)", "getmetatable(m)"}
local objs = {"{v = r}", "{v = r, r}", "{v = 'a', 0.5}", "{v = z, w = r + 0.5}", "{0, v = 0.5, w = 'b'}"}
local function var () return pick(vars) end
local function cond ()
  if one and not chance(5) then return (pick{"c", "d", "e", "x", "not x"}) end
  return pick{"c", "d", "e", "c", "d", "e", "V == nil", "V == nil", "V ~= nil", "V", "not V", "V == K", "V ~= K", "V == W"}
    :gsub("V", var()):gsub("K", pick(consts)):gsub("W", var())
end
local function stat (deep)
  local c = R(deep < 3 and 11 or 6)
  if one and not chance(5) then c = deep < 3 and R(8, 13) or 11 end  -- (mostly tests)
  if c <= 3 then return ("%s = %s "):format(var(), pick(consts))
  elseif c == 4 then return ("%s = %s "):format(var(), pick{"nil", var()})
  elseif c == 5 then return ("n = n + (%s and 1 or 2) "):format(var())
  elseif c == 6 then return ("%s = %s %s %s "):format(var(), var(), pick{"or", "and"}, pick(consts))
  elseif c >= 11 then return ("if %s then return %s, n end "):format(cond(), var()) end
  return ("if %s then %s%s%send "):format(cond(), stat(deep + 1), chance(2) and stat(deep + 1) or "",
    chance(2) and "else " .. stat(deep + 1) or "")
end
w "local z = {} local M = setmetatable({}, z)"
w "local function show (v) return type(v) == 'table' and 'T' or tostring(v) end"
for f = 1, 8 do
  consts, vars = {"nil"}, {"x", "y", "p.x", "p.y"}
  one = chance(2) and pick(reads)
  for _ = 1, R(2) do
    consts[#consts + 1] = pick{"0", "0", "0.0", "1", "1.0", "false", "true", "'a'", "''", "2.5", "z", "{}", "-0.0"}
  end
  for _ = 1, one and 3 or R(3) do table.remove(vars) end
  w(("local function f%d (c, d, e, o, s, b, m) local n, x, y = 0, %s, %s local p = {x = %s}"):format(f,
    one or chance(2) and "nil" or pick(consts), one and chance(2) and one or pick(consts), pick(consts)))
  local loop = chance(3)
  if loop then w(("for i = 1, %d do"):format(R(2, 5))) end
  for _ = 1, R(5) do w(stat(0)) end
  if loop then w(chance(2) and "c, d, e = d, e, c end" or "end") end
  w "return x, y, p.x, p.y, n end"
  w(("for r = 1, %d do for q = 0, 15 do local o = q > 7 and %s or {w = r}"):format(pick{100, 300}, pick(objs)))
  w(("local x, y, px, py, n = f%d(q & 1 == 0, q & 2 == 0, q & 4 == 0, o, 'ab', q // 8 + 2, q > 7 and M or z)"):format(f))
  w "if r % 37 == 1 then print(r, q, show(x), show(y), show(px), show(py), n) end end end"
end
finish()
