-- keys that are floats without an integer value, or booleans, in regions
local nan = 0/0
local function show (t)  -- (the order is that of the nodes)
  local s = {}
  for k, v in pairs(t) do s[#s + 1] = tostring(k) .. "=" .. tostring(v) end
  return table.concat(s, " ")
end
-- the place of each key, also of very small and large ones
local t = {}
for _, k in ipairs{0.5, -0.5, 1.5, 0.1, -0.1, 1/3, 1e300, -1e300, 1e-300, 5e-324, -5e-324, 2.2250738585072014e-308,
                   2.225073858507201e-308, 1.7976931348623157e308, math.huge, -math.huge, math.pi, 2^63, -2^63 - 2048, 1e15 + 0.5} do
  t[k] = k
end
print(show(t))
-- read and stored; keys come to be, and go
local function get (t, n, step) local s = 0 for i = 1, n do s = s + (t[i * step] or 100) end return s end
local list = {}
for i = 1, 64 do list[i] = i; list[i + 0.5] = -i end
print(get(list, 200, 0.5), get(list, 200, 0.5), get(list, 200, 1.0), get(list, 200, 0.25))
local function put (t, n, step, v) for i = 1, n do t[i * step] = v and i end end
for r = 1, 4 do
  local t = {}
  put(t, 200, 0.5, true); put(t, 100, 1.0, true); put(t, 100, 0.25, r % 2 == 0)
  print(show(t))
end
local memo = {}
local function f (x) local r = memo[x]; if r == nil then r = x * x; memo[x] = r end return r end
local s = 0
for i = 1, 1000 do s = s + f(i % 50 / 4) end
print(s, show(memo))
-- NaN: nothing to read, an error to store
local function some (t, k, v) for i = 1, 200 do if i == 150 then k = nan end t[k] = v end end
print(pcall(some, {}, 0.5, 1))
local function read (t, k) local n = 0 for i = 1, 200 do if i == 150 then k = nan end if t[k] then n = n + 1 end end return n end
print(read({[0.5] = 1}, 0.5))
-- the key changes its type, there is a metatable, the value is nil
local log = {}
local M = setmetatable({[0.5] = "a"}, {__index = function (_, k) log[#log + 1] = tostring(k); return "i" end,
                                       __newindex = function (t, k, v) log[#log + 1] = tostring(k); rawset(t, k, v) end})
local function each (t, keys, v)
  local s
  for i = 1, 200 do local k = keys[i % #keys + 1]; s = t[k]; if v then t[k] = v end end
  return s
end
for _, keys in ipairs{{0.5}, {0.5, 2.0}, {0.5, 1.5}, {true, false}, {0.5, "x", true, 3}, {print, 2.5}} do
  log = {}; print(tostring(each(M, keys)):gsub("0x%x+", ""), #log)
  log = {}; print(tostring(each(M, keys, "v")):gsub("0x%x+", ""), #log)
end
-- true and false as keys
local B = {[true] = 1, [false] = 2}
for i = 1, 200 do B[i % 3 == 0] = B[i % 2 == 0] + 1 end
print(B[true], B[false], show{[true] = 1}, show{[false] = 1, x = 2 > 1})
for i = 1, 200 do B[true] = nil; if B[true] then print(i) end B[true] = i end
print(B[true])
-- constants
local C = {[0.5] = 1, [true] = 2, [1e300] = 3}
local n = 0
for i = 1, 200 do C[0.5] = C[0.5] + 1; n = n + C[0.5] + C[true] + C[1e300] + (C[0.25] or 1) end
print(n)
