-- 'collectgarbage' in a loop with another option than "count", nil or none
local function other (n, what)
  local s = 0
  for i = 1, n do
    local t = {i}
    if i % 50 == 0 then s = s + (collectgarbage(what) and 1 or 1) end
    if i % 60 == 0 then s = s + collectgarbage() end
    if i % 70 == 0 then s = s + collectgarbage(nil) end
    if i % 45 == 0 then s = s + (collectgarbage("step") and 1 or 1) end
    s = s + t[1]
  end
  return s
end
for i = 1, 20 do other(100, "count") end
print(other(300, "count"))
