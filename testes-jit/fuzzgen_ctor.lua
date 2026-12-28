-- random programs: small functions with table constructors and calls whose last argument is open
-- (table.unpack, select, '...', pcall), one inside the other, and the list functions on what
-- comes out; each function runs with all values of three conditions, 'z' counts its loops down and
-- 'g' is table.unpack in most rounds
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local function var () return pick{"a", "b", "v"} end
local function list () return pick{"t", "t", "u", "w"} end
local function value ()
  return pick{"0", "1", "nil", "false", "'k'", "2.5", "n", "x", "{}", "{n}", "{x = n}", var(), var(), "L[1]", "L[2]", "L.x", "#L"}
    :gsub("L", list)
end
local function open ()
  return pick{"table.unpack(L)", "table.unpack(L)", "table.unpack(L, K)", "table.unpack(L, K, K)", "...", "two(V, V)", "id(...)",
    "select(K, ...)", "select(2, V, V, V)", "id(table.unpack(L))", "pcall(id, V, V)", "string.byte('abcd', K, K)",
    "table.unpack({V, V})", "id()", "g(L)", "g(L)"}
    :gsub("L", list):gsub("K", function () return pick{"1", "2", "3", "n"} end):gsub("V", value)
end
local function ctor ()
  local t = {}
  for i = 1, R(0, 4) do t[i] = (chance(9) and "x = " or chance(12) and ("[%d] = "):format(R(5)) or "") .. value() end
  if chance(2) then t[#t + 1] = open() end
  return "{" .. table.concat(t, ", ") .. "}"
end
local function cond ()
  return pick{"c", "d", "e", "c", "d", "e", "V", "not V", "V == nil", "L[1]", "L[2] == V", "#L > 2", "L == L"}:gsub("V", var):gsub("L", list)
end
local function change ()
  return pick{"table.insert(L, V)", "table.insert(L, 1, V)", "table.remove(L)", "table.remove(L, 1)", "table.move(L, 1, 2, 2)",
    "table.move(L, 1, #L, 2, L)", "L[#L + 1] = V", "L[#L] = nil", "L[2] = V", "L, L = L, L", "L = C", "L = C", "L = C",
    "L = table.pack(O)", "L.x = V", "L = {table.unpack(L)}", "L = {n, table.unpack(L, 1, 3)}"}
    :gsub("L", list):gsub("V", value):gsub("C", ctor):gsub("O", open)
end
local function stat (deep)
  local function block () return stat(deep + 1) .. (chance(2) and " " .. stat(deep + 1) or "") end
  local c = R(deep < 3 and 17 or 11)
  if c <= 5 then return change()
  elseif c <= 7 then return ("%s = %s"):format(var(), value())
  elseif c == 8 then return "a, b, v = " .. open()
  elseif c == 9 then return ("%s = select('#', %s)"):format(var(), open())
  elseif c == 10 then return ("s = s .. show(%s)"):format(list())
  elseif c == 11 then return ("%s = show(%s)"):format(var(), ctor())
  elseif c <= 14 then return ("if %s then %s else %s end"):format(cond(), block(), block())
  elseif c <= 16 then return ("for i = 1, %d do %s end"):format(R(2, 5), block()) end
  return ("while %s do z = z - 1 if z < 0 then break end %s end"):format(cond(), block())
end
w "local function two (p, q) return q, p end"
w "local function id (...) return ... end"
w "local function last (t, i) i = i or 1 if t[i] == nil or i > 9 then return t[i - 1], i end return last(t, i + 1) end"
w [[local function show (v, deep)
  if type(v) ~= 'table' then return (tostring(v):sub(1, 60)) elseif deep then return '{}' end
  local s = '{'
  for i = 0, 7 do s = s .. show(v[i], 1) .. ' ' end
  return s .. show(v.x, 1) .. show(v.n, 1) .. '}'
end]]
for f = 1, 3 do
  w(("local function f%d (g, c, d, e, x, n, t, z, ...) local a, b, v, s = nil, x, 1, '' local u, w = {}, {}"):format(f))
  w(("u, w = %s, %s"):format(ctor(), ctor()))
  local loop = chance(2)
  if loop then w(("for j = 1, %d do"):format(R(2, 5))) end
  for _ = 1, R(2, 5) do w(stat(loop and 1 or 0)) end
  if loop then w "if #s > 200 then s = '' end if #t > 20 then t = {} end if #u > 20 then u = {} end if #w > 20 then w = {} end end" end
  w "return n, show(a), show(b), show(v), s:sub(-120), show(t), show(u), show(w), t == u, u == w end"
  w(("for r = 1, %d do for q = 0, 7 do"):format(pick{40, 120, 250}))
  w(("local y = {pcall(f%d, r %% %d == 0 and %s or table.unpack, q & 1 == 0, q & 2 == 0, q & 4 == 0, %s, %d, %s, %d%s)}"):format(f, R(2, 7), pick{"last", "last", "two", "id", "next", "table.concat"}, pick{"1", "nil", "'k'", "q", "r"}, R(0, 3),
    pick{"{}", "{1, 2}", "{x = 1}", "{5, 6, 7, x = 0}", "{q, 'a', {}}"}, pick{6, 15, 30}, pick{"", ", 1", ", nil, 2", ", 'v', q", ", 1, 2, 3"}))
  w "for i = 1, 11 do y[i] = tostring(y[i]) end if r % 13 == 1 then print(r, q, table.concat(y, ' ')) end end end"
end
finish()
