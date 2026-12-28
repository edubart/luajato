-- random programs: small functions whose variables are nil or one of a few constants, over many
-- places where ways meet: a constant that comes from one way must not be taken for what the
-- other one had.  Each function runs with all values of its three conditions
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local consts, vars
local function var () return pick(vars) end
local function cond ()
  return pick{"c", "d", "e", "c", "d", "e", "V == nil", "V == nil", "V ~= nil", "V", "not V", "V == K", "V ~= K", "V == W"}
    :gsub("V", var()):gsub("K", pick(consts)):gsub("W", var())
end
local function stat (deep)
  local c = R(deep < 3 and 10 or 6)
  if c <= 3 then return ("%s = %s "):format(var(), pick(consts))
  elseif c == 4 then return ("%s = %s "):format(var(), pick{"nil", var()})
  elseif c == 5 then return ("n = n + (%s and 1 or 2) "):format(var())
  elseif c == 6 then return ("%s = %s %s %s "):format(var(), var(), pick{"or", "and"}, pick(consts)) end
  return ("if %s then %s%s%send "):format(cond(), stat(deep + 1), chance(2) and stat(deep + 1) or "",
    chance(2) and "else " .. stat(deep + 1) or "")
end
w "local z = {}"
w "local function show (v) return type(v) == 'table' and 'T' or tostring(v) end"
for f = 1, 8 do
  consts, vars = {"nil"}, {"x", "y", "p.x", "p.y"}
  for _ = 1, R(2) do
    consts[#consts + 1] = pick{"0", "0", "0.0", "1", "1.0", "false", "true", "'a'", "''", "2.5", "z", "{}", "-0.0"}
  end
  for _ = 1, R(3) do table.remove(vars) end
  w(("local function f%d (c, d, e) local n, x, y = 0, %s, %s local p = {x = %s}"):format(f, chance(2) and "nil" or pick(consts),
    pick(consts), pick(consts)))
  local loop = chance(3)
  if loop then w(("for i = 1, %d do"):format(R(2, 5))) end
  for _ = 1, R(5) do w(stat(0)) end
  if loop then w(chance(2) and "c, d, e = d, e, c end" or "end") end
  w "return x, y, p.x, p.y, n end"
  w(("for r = 1, %d do for q = 0, 7 do local x, y, px, py, n = f%d(q & 1 == 0, q & 2 == 0, q & 4 == 0)"):format(pick{100, 300}, f))
  w "if r % 37 == 1 then print(r, q, show(x), show(y), show(px), show(py), n) end end end"
end
finish()
