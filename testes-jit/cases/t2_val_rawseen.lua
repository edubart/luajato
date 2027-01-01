-- decide: compiled 4, rejected 0;
-- threshold: 100
-- 'rawget' of a name that changes: once a check of its result failed, the next version of the
-- region takes all types that tier 1 saw
local t = setmetatable({a = 1, b = "x", c = {}}, {__index = function () return 7 end})

local function find (t, name)
  local v = rawget(t, name)
  if v ~= nil then return v end
  return 0
end

local names = {"a", "b", "c", "none"}
local n, s, c, none = 0, 0, 0, 0
for i = 1, 3000 do
  for k = 1, 4 do
    local v = find(t, names[k])
    if v == 1 then n = n + 1
    elseif v == "x" then s = s + 1
    elseif v == t.c then c = c + 1
    elseif v == 0 then none = none + 1 end
  end
end
print(n, s, c, none)
