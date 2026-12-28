-- random programs: small functions whose loops the region compiler gives up, since what they
-- get changes its type from call to call, inlined right before, behind and in other loops:
-- the counters are set up as a function begins, so that nothing stands between.
-- (Nothing goes by the order of 'pairs')
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local n, counters = 0, {}            -- for new names; those of this function
local function new (s) n = n + 1; return s .. n end
local function add (e) return ("s = (s + %s) %% 1021 "):format(e) end
local nf = R(2, 3)
local vals = {"{i, 2, 3}", "{1.5, i}", "{x = i}", "{x = i, y = 0.5, 7}", "{}", "{{i}, {x = 1}}",
  "{'a', i, 'b'}", "{x = {1, 2}}", "A", "B", "C", "D", "E", "setmetatable({i}, M)",
  "setmetatable({x = i}, M)", "{f1, i}", "{next = {next = {x = i}}}", "{[i] = i}"}
local odd = {"nil", "i", "i + 0.5", "'abc'", "false", "f1", "M"}
local strange = chance(4)
local function value () return strange and chance(9) and pick(odd) or pick(vals) end
-- an argument: one value, or several by turns or one after the other
local function argument ()
  return pick{value(), "V[i % 3 + 1]", "V[i // 40 % 3 + 1]",
    ("(i %% %d == 0 and %s or %s)"):format(R(2, 5), value():gsub("^nil$", "false"), value()),
    ("(i > %d and %s or %s)"):format(R(30, 300), value():gsub("^nil$", "false"), value())}
end
local function number (v)
  return pick{"(type(V) == 'number' and V or 1)", "(tonumber(V) or 2)", "(V and 1 or 3)", "#type(V)",
    "(type(V) == 'table' and rawlen(V) or 0)", "(V == last and 1 or 0)"}:gsub("V", v)
end
local loop
-- what a loop does with 'v'; 'free': in any order; 'at': the function's number (0: a caller)
local function body (v, x, free, at, deep)
  local t = {}
  for _ = 1, pick{1, 1, 1, 2, 3} do
    local k = R(10)
    if k == 1 then t[#t + 1] = ("r = {%s} "):format(v)
    elseif k == 2 then t[#t + 1] = ("r[#r + 1] = %s "):format(free and "s" or v)
    elseif k == 3 then t[#t + 1] = free and "r = {r} " or ("last = %s "):format(v)
    elseif k == 4 then t[#t + 1] = free and "last = nil " or ("last, r = r, {last, %s} "):format(v)
    elseif k == 5 then t[#t + 1] = "o.x = o.x + 1 "
    elseif k == 6 and at ~= 1 then
      t[#t + 1] = add(("(f%d(%s, 2))"):format(at == 0 and R(nf) or R(at - 1), pick{v, x}))
    elseif k == 7 and deep < 2 then t[#t + 1] = loop(pick{v, x}, at, deep + 1, free)
    elseif k == 8 and not free then
      t[#t + 1] = ("if %s then %s end "):format(pick{"s > 9", "c > 1", "s % 3 == 1", v, "not last"},
        pick{"break", "break", at == 0 and "o.x = 0" or "do return s end", "last = nil"})
    else t[#t + 1] = add((free and number(v):gsub("last", "nil") or number(v))) end
  end
  return table.concat(t)
end
function loop (x, at, deep, free)
  local k, v, c = at == 0 and R(5, 20) or R(13), new "v", new "c"
  local function b (v, any) return body(v, x, free or any, at, deep):gsub("%f[%w]c%f[%W]", c) end
  local count = chance(2) and "" or c .. " = 0 "
  counters[#counters + 1] = c
  if k <= 3 then
    local f = pick{"for K, V in pairs(X) do ", "for V in pairs(X) do ", "for K, V in next, X do "}
    return count .. f:gsub("%u", {K = new "k", V = v, X = x}) .. b(v, true) .. "end "
  elseif k <= 5 then return ("%sfor %s, %s in ipairs(%s) do %s = %s + 1 %send "):format(count, new "k", v, x, c, c, b(v))
  elseif k == 6 then return ("%sfor %s in it, %s, 0 do %send "):format(count, v, x, b(v))
  elseif k == 7 then
    return ("%sfor %s = %s, %s do %s = %s + 1 %send "):format(count, v, pick{"1", "0.5", "m"},
      pick{"m", "3", "m + 1.5", ("#%s"):format(x)}, c, c, b(v))
  elseif k == 8 then  -- along a chain
    counters[#counters + 1] = v
    return ("%s = %s %swhile type(%s) == 'table' and %s < 4 do %s = %s + 1 %s%s = %s end "):format(v, x,
      count, v, c, c, c, b(v), v, v .. pick{".x", "[1]", ".next", ".next or " .. v .. "[2]"})
  end
  local step, lim = ("%s = %s + 1 "):format(c, c), pick{"m", "3", "i % 5", "s % 4"}
  if at > 0 then lim = lim:gsub("i ", "m ") end
  step = pick{step .. b(c), b(c) .. step}
  return count .. (k % 3 == 0 and ("repeat %suntil %s >= %s "):format(step, c, lim) or
    k % 3 == 1 and ("while true do %sif %s > %s then break end end "):format(step, c, lim) or
    ("while %s < %s do %send "):format(c, lim, step))
end
w "local M = {__index = function (t, k) for i = 1, 2 do if k == i then return i end end end}"
w "local function it (s, i) if i < 3 then return i + 1, s end end"
w "local A, B, C, D, E = {1, 2, 3}, {x = 1, y = 2}, {0.5, 'x', {}}, {}, {x = {x = {}}, next = {1}}"
w "local f1, f2, f3, V"
local function func (head, b)        -- a function with the text 'b'
  w(("%s local s, r, o, last = 0, {}, {x = 1} local %s = 0%s %sreturn s + #r + o.x end"):format(head,
    table.concat(counters, ", "), (", 0"):rep(#counters - 1), b))
  counters = {}
end
for f = 1, nf do
  func(("f%d = function (x, m)"):format(f), loop("x", f, 1) .. (chance(8) and loop("x", f, 1) or ""))
end
for g = 1, 4 do
  local t = {}
  local function call ()
    local c = ("f%d(%s, %s)"):format(R(nf), chance(3) and "p" or argument(), pick{"2", "i % 4", "3.0", "s % 3"})
    return pick{"local q = C ", "local q = C " .. add "q", add "C", "o.x = C ", "C ", "if C > 3 then s = s + 1 end ",
      "local h, q = pcall(function () return C end) if h then s = s + q end ", "for q = 1, C % 4 do s = s + q end ",
      "while m < C % 3 do m = m + 1 end ", "repeat o.x = o.x + 1 until C >= o.x % 3 ",
      "if i % 7 == 6 then return C end "}:gsub("C", function () return c end)
  end
  for _ = 1, pick{1, 1, 1, 2, 3} do
    local c = call()
    if chance(4) then c = ("if i %% %d > 0 then %send "):format(R(2, 4), c .. (chance(2) and loop("p", 0, 1) or "")) end
    if chance(4) then t[#t + 1] = loop("p", 0, 1) end
    t[#t + 1] = c
    if not chance(4) then t[#t + 1] = loop("p", 0, 1) end
  end
  local b = table.concat(t)
  if chance(3) then
    b = pick{"for _ = 1, 3 do %send ", "local z = 0 while z < 3 do z = z + 1 %send ",
      "local z = 0 repeat z = z + 1 %suntil z > 2 "}:format(b)
  end
  b = "m = 2 " .. b; counters[#counters + 1] = "m"
  func(("local function g%d (i, p)"):format(g), b)
end
w(("local i, sum = 1, 0; V = {%s, %s, %s}"):format(value(), value(), pick(vals)))
local turns, p = pick{150, 400, 1500}, argument()
for g = 1, 4 do                      -- its caller inlines it, or calls it by 'pcall'
  if chance(4) then
    w(("for j = 1, %d do i = j; local ok, v = pcall(g%d, i, %s); sum = (sum + (ok and v or 1)) %% 100003 end")
      :format(turns, g, p))
  else
    w(("print(pcall(function () for i = 1, %d do sum = (sum + g%d(i, %s)) %% 100003 end end))"):format(turns, g, p))
  end
  w "print(sum)"
end
finish()
