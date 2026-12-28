-- Every kind of statement right in front of every kind of loop.  The first instruction of a loop
-- opens it; twice a region went past that one (behind a call whose own loop was given up, and
-- behind a library call with a test of its result), and the loop never ended.
-- 'pre' sets x; the loops count in n and go by x, y (nil at first) and c (0)
local pre = {
 "x = tonumber(s)", "x = s:find('b')", "x = s:match('%d')", "x = next(t)",
 "x = math.tointeger(i)", "x = t.a",
 "x = t[i]", "x = t.z", "x = i > 3", "x = not x", "x = x or i", "x = x and i", "x = #t",
 "x = s .. i",
 "x = -i", "x = i // 2", "x = {i}", "x = g(i)", "x = g2(t)", "x = select(2, i, t.a)", "x = (...)",
 "x = type(i) == 'number'",
 "x = m.f", "x = m + 1", "x = m.x", "t.a = i", "t[i] = i", "up = i", "x = up",
 "local a, b = s:find('b') x = a",
 "local a, b = g(i), g2(t) x = b", "local q <const> = i x = q", "x = nil", "x = i x = nil",
 "if i > 2 then x = i end",
 "if i > 2 then x = i else x = nil end", "for j = 1, 2 do x = j end",
 "for k in pairs(t) do x = k end",
 "for k, v in ipairs(t) do x = v break end", "for k in pairs(t) do local r = {k} x = r[1] end",
 "while x do x = nil end", "repeat x = i until x",
 "do local y = i x = y end", "x = pcall(g, i)", "x = math.max(i, 3)", "x = s:byte(i)",
 "x = s:sub(2, 3)", "x = rawget(t, i)",
 "x = getmetatable(t)", "x = t.f and t.f(i)", "x = t == s", "x = i < 3 and i or nil",
 "local y = x x = y", "x = string.format('%d', i)",
 "x = s < 'b'", "x = m == t", "x = m < m", "x = table.unpack(t, 1, 2)",
 "x = function() return i end", "x = i ~ 3", "x, y = y, x",
}
local loops = {
 "while x do n = n + 1 x = nil end", "while x and n < 1e6 do n = n + 2 x = false end",
 "repeat n = n + 1 x = nil until not x",
 "repeat local c = x n = n + (c and 1 or 2) x = nil until not c",
 "while c < 3 do c = c + 1 if x then n = n + 1 end end",
 "while true do c = c + 1 if c > 2 or not x then break end n = n + 1 end",
 "::top:: if x then n = n + 1 x = nil goto top end",
 "::top:: c = c + 1 local z = x if z and c < 3 then n = n + 3 goto top end",
 "repeat y = x c = c + 1 until c > 2 or y",
 "for j = 1, 3 do if x then n = n + j end end",
 "for k, v in ipairs(t) do n = n + k if v == x then break end end",
 "for k in pairs(t) do n = n + 1 end", "while y ~= x do y = x n = n + 1 end",
 "while t.a and c < 4 do c = c + 1 n = n + 1 end",
 "while x == nil do x = i n = n + 1 end", "while not x do x = true n = n + 1 end",
 "repeat c = c + 1 for j = 1, 2 do if x then n = n + 1 end end until c > 1",
 "while c < 2 do c = c + 1 while x do x = nil n = n + 1 end end",
}
local env = [[
local up = 0
local function g(i) if i % 3 == 0 then return nil end return i end
local function g2(t) for k in pairs(t) do if k == 'a' then return k end end end
local m = setmetatable({x = 1}, {__index = function(_, k) return k end,
  __add = function(a, b) return b end, __lt = function() return true end})
]]

-- where both stand: in a counted loop, in a function called often, in an inlined one, and with
-- copies of x between them in loops without a counter
local places = {
  "local x for i = 1, 9 do do %s end end return n",
  "local x local i = (t.i or 0) %% 9 + 1 t.i = i do %s end return n",
  "for w = 1, 3 do n = n + h(w, t, s) end return n",
  "local i = 0 while i < 9 do i = i + 1 %s end return n",
  "local i = 0 repeat i = i + 1 %s if i >= 9 then break end until false return n",
  "local i = 0 ::again:: do i = i + 1 %s end if i < 9 then goto again end return n",
}
local function program (p, loop, place)
  local h, body = "", "local c, y = 0 " .. p .. " " .. loop
  if place == 3 then
    h = "local function h(i, t, s, ...) local n, x = 0 do " .. body .. " end return n end "
  elseif place > 3 then
    if p:find("^x = ") then  -- (x is new: no x on the right)
      p = "local " .. p:gsub("not x$", "not y"):gsub("x or i", "y or i"):gsub("x and i", "y and i")
    else p = "local x " .. p end
    body = "local c, y = 0 " .. p .. (place == 4 and " local q = x " or place == 5 and " local q, r = x, x " or " ") ..
           loop .. (place < 6 and " n = n + (q and 1 or 5)" or "")
  end
  return env .. h .. "return function(t, s, ...) local n = 0 " .. places[place]:format(body) .. " end"
end
for p = 1, #pre do
  local sums = {}
  for place = 1, #places do
    local sum = 0
    for l = 1, #loops do
      local f = assert(load(program(pre[p], loops[l], place)))()
      for q = 1, 25 do
        local t = {q % 7, 2, 3, a = q % 4 ~= 0 and 5 or nil, i = q}
        sum = sum * 3 % 1000003 + f(t, q % 3 == 0 and "12" or q % 5 == 0 and "ab1" or "xyz", q % 2 == 0 and q or nil)
      end
    end
    sums[place] = sum
  end
  print(p, table.concat(sums, " "))
end
