-- decide: deopts 6;
-- a closure's variable has the slot that the limit of a 'for' loop before it had, which
-- counts in floats: the region of that loop does not take the variable for its limit
local from, to, step = 0.0, 3.0, 1.0
local function f (n)
  local s, g = 0.0, function () return 0.0 end
  for i = 1, n do
    for x = from, to, step do s = s + g() end
    local v = i * 0.5
    local w = v + 1
    g = function () v = v + 1.0; w = w + v; return v + w end
    s = s + g()
  end
  return s
end
for r = 1, 300 do f(100) end
print(f(100))
