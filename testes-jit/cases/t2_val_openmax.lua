-- more than 127 open values in one frame (t2.val.openmax): the sets of a frame's slots
-- have 128 bits, so the tables that 'ways' returns last were lost where its two ways meet
local u = 0
local function ways (x)
  local p, q, r = {x}, {x + 1}, {x + 2}
  if x % 3 == 0 then u = u + 1 return 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, p, q, r else u = u + 2 return 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, r, q, p end
end
local function sum (...)
  local n = select("#", ...)
  local q, r = select(n - 1, ...)
  return q[1] * 7 + r[1] * 11 + n
end
local s = 0
local function run (x)
  local a, b, c = {x}, x + 1, {x + 3}
  local v = sum(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, ways(x))
  return v + a[1] + b + c[1]
end
for i = 1, 300 do
  s = (s + run(i)) % 1000003
  if i % 50 == 0 then print(i, s, u) end
end
-- open values that end just behind the last slot that a frame can have, given back by a RETURN
-- in tier 1
local q = {1, 2, 3, 4, 5, 6, 7, 8}
for n = 113, 119 do
  local t = {}
  for i = 1, n do t[i] = "v" .. i end
  local vars = "local unpack, q = ... return function (...) local " .. table.concat(t, ",") .. "; return "
  for _, ret in ipairs{"unpack(q)", "select(2, unpack(q))", "v1, unpack(q)", "..."} do
    local f = load(vars .. ret .. " end")(table.unpack, q)
    local bad
    for i = 1, 200 do
      q[8] = i
      if select(-1, pcall(f, table.unpack(q))) ~= i then bad = i; break end
    end
    if bad then print("wrong", n, ret, bad) end
  end
end
