-- decide: entries 100;
-- threshold: 57
-- What indexes a number is an error, and the region is left there ('vraises'), but not with a
-- metatable for numbers: then the instruction runs as in tier 1 and the loop goes on
debug.setmetatable(0, {__index = math})
local function abs (n)
  local s = 0
  for i = -n, n do s = s + i:abs() end
  return s
end
local s = 0
for i = 1, 100 do s = s + abs(50) end
print(s)
