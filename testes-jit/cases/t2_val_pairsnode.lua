-- a region that is entered within a loop over 'pairs' finds the node of the key it is at
-- (luaJ_nodeof): keys of all types, in large and small tables, also in long chains
local objs = {}
local make = {
  string = function (i) return "k" .. i end,
  long = function (i) return ("k"):rep(50) .. i end,
  integer = function (i) return i * 7919 end,
  negative = function (i) return -i * 65536 end,
  large = function (i) return i << 40 end,
  float = function (i) return i + 0.5 end,
  tables = function (i) objs[i] = objs[i] or {}; return objs[i] end,
  functions = function (i) return function () return i end end,
  mixed = function (i)
    return ({i * 3 + 100000, "m" .. i, i + 0.25, {}, print, true})[i % 6 + 1]
  end,
}
local names = {}
for k in pairs(make) do names[#names + 1] = k end
table.sort(names)

local function walk (t)
  local n, s, odd = 0, 0, 0
  for _, v in pairs(t) do
    n = n + 1; s = s + v
    if n % 37 == 0 then odd = odd + #tostring(v); s = s + 0 end  -- (seldom: leaves)
    if n % 74 == 0 then odd = odd .. ""; odd = odd + 0 end
  end
  return n, s, odd ~= nil
end
for _, name in ipairs(names) do
  for _, size in ipairs{1, 3, 40, 2000} do
    local t = {}
    for i = 1, size do t[make[name](i)] = i end
    local n, s
    for _ = 1, size < 100 and 200 or 5 do n, s = walk(t) end
    print(name, size, n, s)
  end
end

-- entries cleared on the way
for _, name in ipairs{"string", "long", "integer", "tables", "mixed"} do
  local t, n = {}, 0
  for i = 1, 3000 do t[make[name](i)] = i end
  for k, v in pairs(t) do
    n = n + 1
    if v % 3 == 0 then t[k] = nil end
    if v % 97 == 0 then n = n + #tostring(v) * 0 end
  end
  print(name, n, (walk(t)))
end

-- long strings as keys, and a loop that is left and entered again at each of them, while
-- keys go and are collected, and values are set by other strings of the same text
do
  local t, n, s = {}, 0, 0
  for i = 1, 2000 do t[make.long(i)] = i end
  local turn = coroutine.wrap(function ()
    for k, v in pairs(t) do
      if v % 3 == 0 then t[k] = nil end
      coroutine.yield(k, v)
    end
  end)
  for k, v in turn do
    n = n + 1; s = s + v
    if n % 500 == 0 then collectgarbage() end
    if v % 5 == 0 and t[k] then t[make.long(v)] = v end
  end
  print(n, s, (walk(t)))
end

-- the same with an error in most turns: floats of all sizes, C functions, light userdata
-- ('upvalueid'), booleans; and many
-- floats, which took a time that grew with their square
local function odd (v) if v % 2 == 0 then error() end return v end
local function catch (t)
  local n, s = 0, 0
  for k, v in pairs(t) do
    local ok, r = pcall(odd, v)
    if ok then s = s + r end
    n = n + 1
    if v % 3 == 0 then t[k] = nil end
  end
  return n, s
end
do
  local t, n = {[math.huge] = 1, [-math.huge] = 2, [true] = 3, [false] = 4, [0.1] = 5}, 5
  local function add (k) if t[k] == nil then n = n + 1; t[k] = n end end
  for i = 1, 400 do
    add(i + 0.5); add(-i - 0.25); add(2.0^-i); add(-2.0^(i + 63)); add(2.0^-1074 * i)
    add(debug.upvalueid(function () return i end, 1))
  end
  for _, lib in ipairs{string, math, table} do
    for _, f in pairs(lib) do if type(f) == "function" then add(f) end end
  end
  print(catch(t) == n, (walk(t)) == n - n // 3)
  local many = {}
  for i = 1, 60000 do many[i + 0.5] = i end
  print(catch(many)); print(walk(many))
end
