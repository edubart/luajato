-- the key of a method was a C function when the region was compiled: it has an address, but is
-- no object whose type the compiler could read
local u = {}
local t = { [print] = function(x) return x + 1 end, [u] = function(x) return x + 10 end }
local v = setmetatable({}, {__index = t})
local function f(k, n, k2)
  local s = 0
  for i = 1, n do
    s = s + v[k](i)
    if i % 97 == 0 then k, k2 = k2, k end
  end
  return s
end
local s = 0
for c = 1, 300 do s = s + f((c % 3 == 0) and print or u, 100, u) end
print(s)
