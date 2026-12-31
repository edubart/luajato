-- 'getmetatable' of a table whose metatable has a '__metatable'
local function name (o, n) local r for i = 1, n do r = getmetatable(o) end return r end
local M = {__metatable = "locked"}
local a, b = setmetatable({}, M), setmetatable({}, {__metatable = false})
local c, d = setmetatable({}, {__index = M}), {}
print(name(a, 200), name(b, 200), name(c, 200) == M, type(name(c, 200)), name(d, 200), name(a, 200), name("x", 200).__index == string)
local function change (o, m, n)
  local s = {}
  for i = 1, n do
    if i == 150 then m.__metatable = 12 elseif i == 160 then m.__metatable = nil elseif i == 170 then m.__metatable = false
    elseif i == 180 then m.other = 1 m.__metatable = "new" end
    s[#s + 1] = tostring(getmetatable(o) == m and "itself" or getmetatable(o))
  end
  return table.concat(s, " ", 140)
end
for _ = 1, 3 do M.__metatable = "locked"; M.other = nil; print(change(a, M, 200)) end
print(pcall(function () for i = 1, 200 do setmetatable(i < 190 and {} or a, M) end end))
