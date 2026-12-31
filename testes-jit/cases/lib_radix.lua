-- 'table.sort' of many numbers or strings (a radix sort), and 'table.concat' of strings
-- whose length is known ahead: against sorting with an order function
local unpack = table.unpack
local seed = 7
local function rnd (n) seed = (seed * 1103515245 + 12345) % 2147483648; return seed // 8 % n + 1 end

local function show (t)
  local h, k = 5381, #t
  for i = 1, k do
    local s = math.type(t[i]) == "float" and string.format("%a", t[i]) or tostring(t[i])
    for j = 1, #s do h = (h * 33 + s:byte(j)) % 1000000007 end
    h = h * 33 % 1000000007
  end
  return k .. ":" .. h
end

local lens = {2, 3, 63, 64, 65, 200, 1500}
local gens = {
  ints = function () return rnd(1000000) - 500000 end,
  few = function () return rnd(3) end,
  wide = function () return rnd(2147483647) * rnd(2147483647) * (rnd(2) * 2 - 3) end,
  ends = function () return ({math.mininteger, math.maxinteger, 0, -1, 1})[rnd(5)] end,
  floats = function () return (rnd(1000000) - 500000) / 7 end,
  odd = function () return ({1/0, -1/0, 0.0, 5e-324, -5e-324, 1.5, 2^1000, -2^1000})[rnd(8)] end,
  zeros = function () return ({0.0, -0.0, 1.0})[rnd(3)] end,
  mixed = function (i) return i % 2 == 0 and rnd(100) or rnd(100) + 0.5 end,
  strs = function () return "key" .. rnd(100000) end,
  nuls = function () return ("\0"):rep(rnd(12) - 1) .. ({"", "a", "\255"})[rnd(3)] end,
  bytes = function () return string.char(rnd(256) - 1, rnd(2) + 126, rnd(256) - 1) end,
  long = function () return ("x"):rep(30 + rnd(20)) .. rnd(1000) end,
  same = function () return "all the same" end,
  parts = function () return ("prefix/"):rep(rnd(4)) .. rnd(50) end,
  empty = function () return rnd(4) == 1 and "" or "k" .. rnd(9) end,
}
local names = {}
for k in pairs(gens) do names[#names + 1] = k end
table.sort(names)
for _, name in ipairs(names) do
  for _, n in ipairs(lens) do
    local t, u = {}, {}
    for i = 1, n do t[i] = gens[name](i); u[i] = t[i] end
    table.sort(t); table.sort(u, function (a, b) return a < b end)
    local ok = true
    for i = 1, n do ok = ok and t[i] == u[i] and math.type(t[i]) == math.type(u[i]) end
    print(name, n, ok, name == "zeros" and "" or show(t))
  end
end

-- a NaN: whatever stock Lua does; items beyond the sorted ones stay
local t = {}
for i = 1, 100 do t[i] = i % 10 + 0.5 end
t[50] = 0/0
print(pcall(table.sort, t))
print(show(t) ~= nil, #t)

-- tables that collections look at while they are sorted
local keep = setmetatable({}, {__mode = "v"})
for r = 1, 30 do
  local a = {}
  for i = 1, 300 do a[i] = "s" .. rnd(1000) .. ("z"):rep(rnd(60)) end
  keep[r] = a
  table.sort(a)
  if r % 10 == 0 then collectgarbage() else collectgarbage("step") end
  for i = 2, #a do assert(a[i - 1] <= a[i]) end
end

-- concat
for _, n in ipairs {0, 1, 2, 40, 400} do
  for _, l in ipairs {0, 1, 39, 40, 41, 600} do
    local a = {}
    for i = 1, n do a[i] = string.char(97 + i % 26):rep(l + i % 3) end
    for _, sep in ipairs {"", ",", (", "):rep(30), 7} do
      local s = table.concat(a, sep)
      local w = ""
      for i = 1, n do w = w .. a[i] .. (i < n and sep or "") end
      assert(s == w and #s == #w)
    end
    if n > 2 then
      assert(table.concat(a, "-", 2, n - 1) == table.concat(a, "-", 2, n - 2) .. "-" .. a[n - 1])
      print(pcall(table.concat, a, ",", 0, n))
      print(pcall(table.concat, a, ",", 1, n + 1))
      print(#table.concat(a, ",", n, n), table.concat(a, ",", n, n - 1) == "",
            table.concat(a, ",", math.maxinteger, math.mininteger) == "")
      a[n // 2] = 12.5
      print(#table.concat(a, ","))
      a[n // 2] = {}
      print(pcall(table.concat, a, ","))
      a[n // 2] = nil
      print(pcall(table.concat, a, ",", 1, n))
    end
  end
end
local big = {}
for i = 1, 300 do big[i] = "0123456789" end
big = setmetatable(big, {__index = function (_, i) return "<" .. i .. ">" end, __len = function () return 305 end})
print(#table.concat(big), table.concat(big, ",", 299))
local key = {[table.concat(big)] = 1}
print(key[table.concat(big)], key[table.concat(big) .. ""])

-- more table layouts than the JIT gives numbers in a small run: their fields stay right
local sum = 0
for i = 1, 1500 do
  local f = load(("local n = ... local s = 0 for i = 1, n do local o = {a%d = i, b%d = 2, c = 3}; " ..
                  "o.d = o.a%d; s = s + o.d + o.b%d end return s"):format(i, i, i, i))
  sum = sum + f(3)
end
print(sum)

-- code of many functions, freed in between and made again
local fs = {}
for i = 1, 3000 do
  local k = i % 500 + 1
  fs[k] = load(("local x = ... ; for i = 1, 3 do x = x + %d end return x"):format(i))
  sum = sum + fs[k](i) + fs[k](1)
  if i % 700 == 0 then for j = 1, #fs, 2 do fs[j] = false end; collectgarbage() end
end
print(sum)
