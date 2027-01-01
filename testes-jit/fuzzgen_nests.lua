-- fuzzgen_nests.lua SEED: every nest of up to four loops of eight kinds, 'if's, 'break's, jumps to
-- the end of a turn, returns and statements, 300 small functions in a program: seeds that follow
-- each other go on where the last one ended (471 of them have all), and choose what the statements
-- do.  Then 60 larger nests by chance.  'fuzzgen_nests.lua SEED FUNCTIONS': so many of each
local FNS, FIRST = 300, 4
local kinds = {"while", "repeat", "num", "down", "pairs", "ipairs", "iter", "goto"}

-- the number of blocks of 'n' statements, and of statements that hold 'n' with themselves; in a
-- loop, too, there are 'break' and 'cont'
local sizes = {}
local function memo(name, f)
  return function(n, loop)
    local key = name .. n .. (loop and "l" or "")
    sizes[key] = sizes[key] or f(n, loop)
    return sizes[key]
  end
end
local blocks, stats
blocks = memo("b", function(n, loop)
  if n == 0 then return 1 end
  local r = n == 1 and (loop and 3 or 1) or 0
  for k = 1, n do r = r + stats(k, loop) * blocks(n - k, loop) end
  return r
end)
stats = memo("s", function(n, loop)
  if n == 1 then return 1 + #kinds end
  local r = blocks(n - 1, true) * #kinds + blocks(n - 1, loop)
  for k = 1, n - 2 do r = r + blocks(k, loop) * blocks(n - 1 - k, loop) end
  return r
end)
-- the i-th of them, from 0 on: a block is a list of {kind, block, block}
local blockat, statat
function blockat(n, loop, i)
  if n == 0 then return {} end
  if n == 1 then
    local ends = loop and {"ret", "break", "cont"} or {"ret"}
    if i < #ends then return {{ends[i + 1]}} end
    i = i - #ends
  end
  for k = 1, n do
    local rest = blocks(n - k, loop)
    local here = stats(k, loop) * rest
    if i < here then return {statat(k, loop, i // rest), table.unpack(blockat(n - k, loop, i % rest))} end
    i = i - here
  end
end
function statat(n, loop, i)
  if n == 1 then
    if i == 0 then return {"stat"} end
    return {kinds[i], {}}
  end
  local here = blocks(n - 1, true) * #kinds
  if i < here then return {kinds[i % #kinds + 1], blockat(n - 1, true, i // #kinds)} end
  i = i - here
  here = blocks(n - 1, loop)
  if i < here then return {"if", blockat(n - 1, loop, i)} end
  i = i - here
  for k = 1, n - 2 do
    local rest = blocks(n - 1 - k, loop)
    here = blocks(k, loop) * rest
    if i < here then return {"if", blockat(k, loop, i // rest), blockat(n - 1 - k, loop, i % rest)} end
    i = i - here
  end
end

local seed, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
FNS = tonumber(arg[2]) or FNS
if arg[2] == "40" then FNS = 300 end  -- (what fuzz.sh gives to all)

w [[
local function iter(n, c) if c < n then return c + 1 end end
local lists = {}
local function list(n)
  local t = lists[n]
  if not t then t = {}; for i = 1, n do t[i] = i * 3 end; lists[n] = t end
  return t
end
local count, closed, ticks = 0, 0, 0
local function up(i) count = (count + i) % 11 return count end
local function rare(x) ticks = ticks + 1 if ticks % 23 == 0 then return x end return 1 end
local function some(x) if x % 3 == 0 then return nil end return x end
local function two(x, y) if x % 2 == 0 then return y, x end return x end
local kept, nkept = {function() return 1 end, function() return 2 end}, 0
local function keep(f) nkept = nkept % 3 + 1 kept[nkept] = f end
local closing = {__close = function(o) closed = (closed * 3 + o.k) % 10007 end}
local function closer(k) return setmetatable({k = k}, closing) end
local function show(v) return type(v) == "table" and "T" or type(v) == "function" and "F" or tostring(v) end
local yield = coroutine.yield
local M = {__add = function() return 3 end, __sub = function(_, b) return b.n end,
  __lt = function(_, b) return type(b) == "number" and b % 3 == 0 end, __len = function(t) return t.n end,
  __index = function(_, k) return type(k) == "number" and k * 2 or 4 end,
  __newindex = function(t) t.n = t.n % 100 + 1 end,
  __call = function(_, i) if i % 4 == 0 then return nil end return i, 2 end,
  __eq = function(a, b) return a.n > b.n end, __concat = function() return "xyz" end,
  __pairs = function(t) return function(_, k) k = (k or 0) + 1 if k < 5 then return k, k end end, t end}
local m, m2 = setmetatable({n = 1}, M), setmetatable({n = 5}, M)
local function run(id, f, how)
  if how == "yield" then
    local g = f
    f = function(n)
      local co = coroutine.wrap(function() return "end", g(n) end)
      local x, y, z = co()
      while x ~= "end" do x, y, z = co(n) end
      return y, z
    end
  end
  local r, q = 0, 0
  local function call(n)
    local ok, a, b = pcall(f, n)
    if not ok and type(a) == "string" then a = #a end
    r = (r * 3 + (tonumber(a) or 5)) % 99991
    q = q + (tonumber(b) or 0.5)
  end
  for j = 1, 60 do call(j % 7) end
  call(90) call(25) call(3)
  print(id, r, q, count, closed)
end]]

-- what a statement does: '@' is the variable of the innermost loop (or i), '$' a number of its own
local plain = {"o.x = o.x + 1 s = s + o.x", "a[i % 5 + 1] = s % 7", "x = not x", "s = s + up(i)",
  "f = f * 0.5 + i", "s = (s * 3 + 7) % 1000003", "s = (s * 5 + 1) % 1000003", "s = s + @"}
local flavors = {plain, plain,
  -- closures and variables to be closed
  {"keep(function() return @ end)", "local y$ = s keep(function() y$ = y$ + 1 return y$ end)",
   "local z$ <close> = closer(i)", "s = s + kept[1]()", "keep(function() s = s + 1 return s end)",
   "local z$ = i keep(function() return z$ end) z$ = z$ * 2", "s = s + kept[2]()", "s = s + @"},
  -- errors
  {"if i > 4 then s = s + o.none end", "if s % 7 == 3 then s = s + o.none.x end", "if i == 6 then up() end",
   "if s % 11 == 1 then error({}) end", "s = s + rare(o)", "if i > 7 then s = s < o end",
   "local z$ <close> = closer(i) if i > 5 then none(i) end", "s = s + (pcall(up, i > 3 and i or nil) and 1 or 2)",
   "if i > 8 then s = #@ .. x end", "s = s + @"},
  -- metamethods
  {"s = s + (m + i)", "if m < i then s = s + 1 end", "s = s + m.zz", "m.q = i", "s = s + #m",
   "s = s + (m(i) or 1)", "if m == m2 then s = s + 1 end", "m.n = i", "s = s + (i - m)", "s = s + #(m .. i)",
   "for _, v in pairs(m) do s = s + v if v > 2 then break end end", "s = s + (m2[i] or 1)"},
  -- yields
  {"s = s + yield(i)", "yield()", "i = i + (yield(s) & 1)", "s = s + @", "s = s + up(i)", "o.x = o.x + 1 s = s + o.x"},
  -- variables of any type, and objects
  {"b = c", "c = b or i", "b = nil", "b = {x = i, y = b}", "c = b and i or nil", "s = s + (b and 1 or 2)",
   "o.y = b", "b = o.y", "b = o.x", "o = {x = s, y = c}", "l[#l + 1] = b or i", "b = l[i]", "c = l[#l]",
   "s = s + #l", "b, c = c, b", "b = i + 0.5", "s = s + (tonumber(c) or 3) // 1", "b = some(i)", "c = b or c",
   "l[1] = c", "o.x = s", "c = 'x' .. i", "b = type(c) == 'table' and c.x or b", "l = {b, c}",
   "s = s + (b == c and 7 or 1)", "b = some", "c = not b", "o.z = i", "b = o.z", "b, c = two(i, b)",
   "s = s + (type(b) == 'number' and b // 1 or 5)", "s = s + @"},
}
local conds = {"s % 3 == 0", "s % 3 > 0", "i % 2 == 0", "s % 2 == 1", "x", "not x", "a[i % 5 + 1] > 2", "i > 3",
  "s % 5 ~= i % 5", "o.p", "i % 7 < 6", "s < 0", "s >= 0", "b", "not c", "b == c", "type(b) == 'number'"}
local flavor, id
local vars = {}
local function has(b, what)  -- does the block, but not a loop in it, have such a statement?
  for _, s in ipairs(b) do
    if s[1] == what or s[1] == "if" and (has(s[2], what) or s[3] and has(s[3], what)) then return true end
  end
end
local function emit(block, label)
  for _, s in ipairs(block) do
    local k = s[1]
    id = id + 1
    if k == "stat" then
      w((pick(flavor):gsub("[@$]", {["@"] = vars[#vars] or "i", ["$"] = id})))
    elseif k == "break" then w "break"
    elseif k == "cont" then w("goto " .. label)
    elseif k == "ret" then w("do return " .. pick{"", "s, i", "-s", "f, x", "b, s"} .. " end")
    elseif k == "if" then
      w("if " .. pick(conds) .. " then")
      emit(s[2], label)
      if s[3] then w "else" emit(s[3], label) end
      w "end"
    else
      local v, top, bottom = "v" .. id, "t" .. id, "c" .. id
      local n = #vars == 0 and "n" or R(2, 4)
      local last = "end"
      if k == "while" then
        local how = R(5)
        if how <= 2 then w(("local %s = 0 while %s < %s do %s = %s + 1"):format(v, v, n, v, v))
        elseif how == 3 then w(("local %s = %s while %s > 0 do %s = %s - 1"):format(v, n, v, v, v))
        elseif how == 4 then
          w(("local l%s = {} for q = 1, %s do l%s[q] = q end while #l%s > 0 do local %s = table.remove(l%s)")
            :format(v, n, v, v, v, v))
        else
          w(("local l%s = nil for q = 1, %s do l%s = {n = l%s, q = q} end while l%s do local %s = l%s.q l%s = l%s.n")
            :format(v, n, v, v, v, v, v, v, v))
        end
      elseif k == "repeat" then
        w("local " .. v .. " = 0 repeat " .. v .. " = " .. v .. " + 1 do")
        last = "end until " .. v .. " >= " .. n .. pick{"", " or s < 0"}
      elseif k == "num" then w(("for %s = 1, %s do"):format(v, n))
      elseif k == "down" then w(("for %s = %s, 1, -1 do"):format(v, n))
      elseif k == "pairs" then w(("for _, %s in pairs(list(%s)) do"):format(v, n))
      elseif k == "ipairs" then w(("for _, %s in ipairs(list(%s)) do"):format(v, n))
      elseif k == "iter" then w(("for %s in iter, %s, 0 do"):format(v, n))
      else
        -- (a 'break' leaves the loop that only makes one possible)
        w(("local %s = 0 repeat ::%s:: if %s < %s then %s = %s + 1 do"):format(v, top, v, n, v, v))
      end
      if R(3) > 1 then w "i = i + 1" end
      if chance(3) then w("s = s + " .. v) end
      vars[#vars + 1] = v
      local jumps = has(s[2], "cont")
      if jumps and k ~= "goto" and k ~= "repeat" then w "do" end
      emit(s[2], bottom)
      if k == "goto" then w("end ::" .. bottom .. ":: goto " .. top .. " end until true")
      elseif k == "repeat" then w((last:gsub("^end", "end ::" .. bottom .. "::")))
      else w((jumps and "end ::" .. bottom .. ":: " or "") .. "end") end
      vars[#vars] = nil
    end
  end
end
local function nest(name, block)
  id = 0
  local f = R(#flavors)
  flavor = flavors[f]
  w "do local function f(n)"
  w "local s, i, x, f, a, o, b, c, l = 1, 0, true, 1.0, {1, 2, 3, 4, 5}, {x = 1, p = false}, nil, n, {5, 6, 7}"
  emit(block, "none")
  w("return s, i end run(" .. name .. ", f" .. (f == 6 and ", 'yield'" or "") .. ") end")
end
local total = 0
for n = 1, FIRST do total = total + blocks(n, false) end
for j = 0, FNS - 1 do
  local i, n = ((seed - 1) * FNS + j) % total, 1
  local name = i
  while i >= blocks(n, false) do i = i - blocks(n, false); n = n + 1 end
  nest(name, blockat(n, false, i))
end
for j = 1, FNS // 5 do
  local n = R(FIRST + 1, FIRST + 2)
  nest(-j, blockat(n, false, R(0, blocks(n, false) - 1)))
end
finish()
