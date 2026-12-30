-- setmetatable of a table made in the loop, after stores that may have changed it: it has
-- no metatable yet, though the one that was in its slot when this was compiled has
-- threshold: 100
-- decide: compiled 6, rejected 0;
local PM = {__metatable = "prot", __index = {k = 1}}
local C = {}; C.__index = C; C.k = 2
local sink, other = {}, {}
local function prot (k) setmetatable(sink[k], PM) end
local function run (n, m)
  local s = 0
  for i = 1, n do
    local o = {v = i}
    sink[1] = o
    other.z = (i % 2 == 0) and "a" or 1.5
    if m and i % m == 0 then prot(1) end
    setmetatable(o, C)
    s = s + o.k + o.v
  end
  return s
end
for i = 1, 400 do run(10) end
print(run(3000))
print(pcall(run, 100, 7))
print(pcall(run, 3000, 2900))
