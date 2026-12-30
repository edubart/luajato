-- 'select' in a return, with several results or all of them, from the end, and of arguments
-- that are no extra ones

local function run (name, f, ...)
  local r
  for i = 1, 80 do r = f(i, ...) end
  print(name, r, f(300, ...))
end
local function pack (...) return "(" .. table.concat({...}, ",") .. ")" .. select("#", ...) end

-- the function returns what 'select' does
local function count (...) return select("#", ...) end
local function counted (...) local n, m, o = select("#", ...); return n, m, o end
local function rest (a, ...) return select(2, ...) end
local function third (...) return (select(3, ...)) end
local function last (...) return (select(-1, ...)) end
local function last2 (...) return select(-2, ...) end
local function two (...) local a, b = select(2, ...); return a, b end
local function past (...) local a, b, c = select(9, ...); return a, b, c end
run("count", function (n)
  local c = 0
  for i = 1, n do c = c + count(i, nil, nil) + count() * 100 + count(nil) end
  return c
end)
run("counted", function (n)
  local c = 0
  for i = 1, n do
    local a, b, d = counted(i, i)
    if b == nil and d == nil then c = c + a end
  end
  return c
end)
run("rest", function (n)
  local c = 0
  for i = 1, n do
    local a, b, d = rest(1, 2, i, i + 1)
    c = c + a + b * 2 + (d or 7) + (rest(1) or 1) + (rest(1, 2, i) or 9)
  end
  return c
end)
run("from the end", function (n)
  local c = 0
  for i = 1, n do
    local a, b, d = last2(5, i, i + 1)
    c = c + last(1, i) + last(i) * 3 + third(1, 2, i) + a + b * 5 + (d or 1)
  end
  return c
end)
run("two", function (n)
  local c = 0
  for i = 1, n do
    local a, b = two(1, i, 2.5)
    local d, e = two(1, i)
    local f, g, h = past(i, 1)
    if e == nil and f == nil and g == nil and h == nil then c = c + a + b + d end
  end
  return c
end)
run("open", function (n)
  local s
  for i = 1, n do
    s = pack(rest(1, 2, i, "x")) .. pack(rest(1)) .. pack(last2(i, i + 1, i + 2)) .. pack(count(i, i))
    s = s .. #{rest(1, 2, i, i)} .. #{two(1, 2, 3)}
  end
  return s
end)
run("many", function (n)
  local s
  for i = 1, n do s = pack(rest(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, i)) end
  return s
end)

-- the region's own function has them, in a loop and in a return
local function loop (k, ...)
  local s = 0
  for i = 1, 5 do
    local a, b = select(k, ...)
    local c, d, e = select(i, ...)
    local n, m = select("#", ...)
    s = s + (a or 10) + (b or 20) + (c or 30) + (d or 40) + (e or 50) + n + (m or 60)
  end
  return s
end
for i = 1, 60 do loop(i % 3 + 1, i, i + 1, i + 2, i + 3) end
print(loop(1), loop(1, 1), loop(3, 1, 2, 3, 4, 5, 6, 7, 8, 9), loop(4, 1.5, 2.5, nil, 4))
print(loop(-1, 1, 2, 3), loop(math.maxinteger, 1, 2), pcall(loop, 0, 1), pcall(loop, -3, 1, 2))
print(pcall(loop, math.mininteger, 1), pcall(loop, "x", 1), pcall(loop, "2", 7, 8), pcall(loop, 2.0, 7, 8))
print(pcall(loop, 1.5, 1), pcall(loop, nil, 1), pcall(loop))
for i = 1, 300 do count(i, i); rest(i, i, i); last(i, i); two(i, i); past(i) end
print(count(), count(1, nil), rest(1, 2, 3, 4), last(1, 2), last2(1, 2, 3))
print(pcall(last), pcall(last2, 1), pcall(last2), past(1), two(1))

-- of values that are written there
run("written", function (n)
  local c = 0
  for i = 1, n do
    local a, b, d = select(2, i, i + 1, 2.5)
    local e, f = select(-1, "a", i)
    local g, h = select(3, i, i)
    if d == nil and f == nil and g == nil and h == nil then c = c + a + b + e end
    c = c + select("#", i, nil, nil) + select("#x", i) + select("#", pack(i), i) + #{select(2, i, i, i)}
    c = c + (select(2, i, {i}))[1] + #pack(select(2, i, i, "x"))
    select(1, i)
    select("#", i)
  end
  return c
end)
run("of a call", function (n)
  local c = 0
  for i = 1, n do
    c = c + select("#", two(1, i)) + select(2, two(1, 2, i)) + select("#", rest(1, 2, i, i), rest(1, 2, i, i))
    c = c + select(2, math.modf(i + 0.5))
  end
  return c
end)

-- errors, also where no result is asked for
local bad = {0, -4, -100, math.mininteger, 1.5, "x", "", false}
for k = 1, #bad do
  local name = type(bad[k]) == "string" and ("%q"):format(bad[k]) or
               bad[k] == math.mininteger and "math.mininteger" or tostring(bad[k])
  for _, how in ipairs{"select(K, ...)", "local a = select(K, ...)", "return select(K, ...)",
      "local a, b = select(K, ...)", "select(K, 1, 2, 3)", "local a = select(K, 1, 2, 3)",
      "return select(K, 1, 2, 3)"} do
    how = how:gsub("K", name)
    local f = assert(load("local function f (...) " .. how .. " end\n" ..
      "for i = 1, 100 do if i > 95 or ... then f(1, 2, 3) end end", "=f"))
    for i = 1, 3 do f = f or f; local ok, e = pcall(f, i > 1); if i == 3 then print(how, ok, e) end end
  end
end
print(pcall(function (...) for i = 1, 200 do if i > 150 then select(0, ...) end end end, 1))
print(pcall(function (k, ...) for i = 1, 200 do if i > 150 then k = 0 end select(k, ...) end end, 1, 2))

-- another function in its place, late
local select0 = select
run("replaced", function (n)
  local c = 0
  local function f (...) return select(2, ...) end
  for i = 1, n do
    if i == 200 then select = function (a, b, d) return b, d end end
    local a, b = f(i, 2, 3)
    c = c + a + b + count(1, i) + select(1, i, i)
  end
  select = select0
  return c
end)
