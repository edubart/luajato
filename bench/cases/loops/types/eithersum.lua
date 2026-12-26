-- train loop
-- a score that grows by integers or by halves
local function run(n)
  local s, w = 0, 0
  for i = 1, n do
    if i % 3 == 0 then s = s + 0.5 elseif i % 3 == 1 then s = s + 1 else s = s - 1 end
    if s > 1000 then s = 0 end
    w = w + s
  end
  return s .. " " .. w
end
print(run(1000000))
