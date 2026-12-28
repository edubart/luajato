-- string.find, match and gsub, and tonumber, whose results have other types now and then:
-- they are values of any type then, still in the region.
local find, match, gsub, tonumber = string.find, string.match, string.gsub, tonumber
local L = {"  abc", "abc", "", " x = 1", "key = val", "[12] = 3", "7", "0x1p4"}

-- without a test of the first one
local function lead(l) local _, j = find(l, "^%s+") return j end
local function blank(l) return l == "" or find(l, "^%s*$") or find(l, "^%s*#") end
local function keep(l)  -- (all of them at once: each has a slot of its own)
  local a, b = find(l, "%a")
  local c, d = find(l, "%d")
  local e = match(l, "=%s*(.*)")
  local f, g = gsub(l, " ", "_")
  return a, b, c, d, e, f, g
end
local function num(l) local x = tonumber(l) return (x or 0.5) + 1 end
local n, m, s = 0, 0, {}
for r = 1, 40 do
  for i = 1, #L do
    local l = L[i]
    local j = lead(l) if j then n = n + j end
    if blank(l) then m = m + 1 end
    local a, b, c, d, e, f, g = keep(l)
    s[i] = tostring(a) .. tostring(b) .. tostring(c) .. tostring(d) .. tostring(e) .. f .. g
    n = n + num(l)
  end
end
print(n, m, table.concat(s, " "))

-- the first one is a place, a string or nil
local function accept(p, l, pos)
  local s, e, c = l:find("^%s*" .. p, pos)
  if s then return c or s, e end
end
local function place(l, p) local at = match(l, p) return at end
local kinds = {}
for r = 1, 40 do
  for i = 1, #L do
    for _, p in ipairs{"(%a+)", "%[", "()=", "(%d*)()"} do
      local c, e = accept(p, L[i], 1)
      local k = type(c) .. type(e) .. type(place(L[i], p))
      kinds[k] = (kinds[k] or 0) + 1
    end
  end
end
local names = {}
for k, v in pairs(kinds) do names[#names + 1] = k .. v end
table.sort(names)
print(table.concat(names, " "))
local function places(l, n)  -- (only places)
  local s, at = 0, 1
  for i = 1, n do at = match(l, "()%S", at) if not at then at = 1 else s = s + at; at = at + 1 end end
  return s, at
end
print(places("a bc  d", 60))

-- a string that comes to a loop, a call and a table; a coroutine that stops there
local function use(ls, n, f)
  local out = {}
  for i = 1, n do
    local w = match(ls[i % #ls + 1], "%a+")
    out[i % 5 + 1] = w
    f(w, i)
  end
  return out[1], out[2], out[3], out[4], out[5]
end
print(use(L, 60, function() end))
local co = coroutine.wrap(function() return use(L, 60, function(w, i) if i % 13 == 0 then coroutine.yield(w, i) end end) end)
for i = 1, 5 do print(co()) end

-- a replacement that is a function now and then, or always
local function rep(l, r) local a, k = gsub(l, "%a", r) return #a + k end
local up = function(c) return c == "b" and "BB" or nil end
local t = 0
for i = 1, 80 do t = t + rep(L[i % #L + 1], i % 9 == 0 and up or i % 9 == 1 and {a = "xyz"} or "-") end
print(t)
local function always(l, n) local t = 0 for i = 1, n do local a, k = gsub(l, "%a", up) t = t + #a + k end return t end
print(always("abcb", 40))

-- all of them, and none
local function count(...) return select("#", ...), (...) end
local function all(l) return count(find(l, "(%a)(%a)")) end
local a, b = 0, 0
for i = 1, 60 do local x, y = all(L[i % #L + 1]) a = a + x; b = b + (y or 100); find(L[i % #L + 1], "x") end
print(a, b)
