-- train loop
-- global counters written in the loop
hits, total, scale = 0, 0.0, 0.25
local function run(n)
  for i = 1, n do
    local x = i * scale
    if x % 2 < 1 then hits = hits + 1 end
    total = total + x
  end
end
run(600000)
print(hits .. " " .. total)
