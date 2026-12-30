-- a string compared with a constant and the jump by that, in one template: which way comes
-- first, strings that are no short ones, constants that are none, what lives across it
local fn = os.tmpname()
local function long (s)  -- few characters, but no short string ('lua_pushexternalstring')
  local f = io.open(fn, "w"); f:write(s); f:close()
  f = io.open(fn); s = f:read(5000); f:close(); return s
end
local L41 = ("k"):rep(41)
local texts = {"x1", "x2", "x3", "", "a\0b", ("k"):rep(40), L41, ("k"):rep(3000)}
local all = {}
for _, s in ipairs(texts) do all[#all + 1] = s; all[#all + 1] = #s > 0 and long(s) or "none" end
os.remove(fn)

-- chains: 'elseif', 'and', 'or', 'not', the result as a value
local function chain (t, n, from)
  local a, b, c, d, e, f, g, h = 0, 0, 0, 0, 0, 0, 0, 0
  local x, y = 0.5, 1.25
  for i = from, from + n - 1 do
    local s = t[i % #t + 1]
    if s == "x1" then a = a + 1 elseif s == "x2" then b = b + i elseif s == "" then c = c + 1
    elseif s == "a\0b" then d = d + 1 else e = e + 1 end
    if s ~= "x3" then f = f + 1; x = x + y end
    if s == "x1" or s == "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk" then y = y + 0.25 end  -- (40)
    if not (s == "x2") and s ~= "x3" then g = g + i end
    if s == "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk" then h = h + 1 end  -- (41)
    local is = (s == "x3"); if is then h = h + 100 end
    if is and s == "x3" then h = h + 1000 end
  end
  return a, b, c, d, e, f, g, h, x, y
end
-- the same text only, then others: the way that was not expected
for _, s in ipairs(all) do
  local t = {s, s}
  for r = 1, 40 do chain(t, 60, r) end
  print(#s, chain(t, 100, 1))
end
for r = 1, 60 do chain(all, 100, r) end
print(chain(all, 1600, 1))

-- the same question twice, with other work before the second
local function twice (t, n)
  local a, b, c, d = 0, 1, 0, 0.5
  for i = 1, n do
    local s = t[i % #t + 1]
    if s == "x1" then a = a + 1 end
    b = (b * 3 + i) % 1000
    if s == "x1" then c = c + b end
    d = d * 0.5 + b
    if s ~= "x1" then a = a + b end
  end
  return a, b, c, d
end
for r = 1, 40 do twice(all, 50) end
print(twice(all, 800)) print(twice({"x1", "x2"}, 800)) print(twice({"x1", "x1"}, 800))

-- the string in a slot and values in all registers across the slow way
local function many (t, n)
  local a, b, c, d, e, f, g, h, i1, j = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
  local p, q, r, s, u, v, w, x = .5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5
  local k1, k2 = t[1], t[2]
  for i = 1, n do
    if k1 == "x1" then a = a + b; p = p + q else b = b + c; q = q + r end
    if k2 ~= "x2" then c = c + d; r = r + s else d = d + e; s = s + u end
    k1, k2 = k2, t[i % #t + 1]
    e = e + f; f = f + g; g = g + h; h = h + i1; i1 = i1 + j; j = j + i
    u = u + v; v = v + w; w = w + x; x = x + p
  end
  return a, b, c, d, e, f, g, h, i1, j, p, q, r, s, u, v, w, x
end
for r = 1, 30 do many(all, 50) end
print(many(all, 400)) print(many({"x1", "x2"}, 400)) print(many({all[2], all[4]}, 400))

-- the end of a loop, and of one without a counter
local function find (t, k)
  local i = 1
  while t[i] ~= "x3" do i = i + 1 end
  repeat i = i + 1 until t[i] == "a\0b"
  return i
end
for r = 1, 300 do find(all) end
print(find(all), find({"x3", all[10]}), find({"x1", all[6], "", "a\0b"}))

-- a constant on both sides, and one that is only known after inlining
local function is (s, k) return s == k end
local function known (t, n)
  local c = 0
  for i = 1, n do
    if is(t[i % #t + 1], "x1") then c = c + 1 end
    if is("x2", t[i % #t + 1]) then c = c + 100 end
    if is("x3", "x3") then c = c + 10000 end
  end
  return c
end
for r = 1, 40 do known(all, 50) end
print(known(all, 1600))

-- other types come, and an exit right behind the comparison
local function mixed (t, n)
  local c, u = 0, {"", 0}
  for i = 1, n do
    local s = t[i % #t + 1]
    if s == "x1" then u = {s, i} c = c + #u[1] elseif s == "x2" then c = c + u[2] end
  end
  return c, u[1], u[2]
end
for r = 1, 40 do mixed({"x1", "x2", "x3"}, 60) end
print(mixed({"x1", "x2", "x3"}, 600)) print(mixed({"x1", 1, "x2", {}, false, all[2], 2.5, all[4]}, 600))
