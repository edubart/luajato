-- An object given away in many turns gets a version that makes its table in each one, and no more
-- versions after that.
-- threshold: 200
-- decide: compiled 3, rejected 0
local kept = {}
local function often (n, m)
  local s = 0
  for i = 1, n do
    local p = {x = i}
    if i % m == 0 then kept[i % 7] = p end
    s = s + p.x
  end
  return s
end
print(often(20000, 3))
