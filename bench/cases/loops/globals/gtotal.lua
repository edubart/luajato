-- train 55 loop
-- index used several times, then a write to a global
total = 0
local function run(n)
  for i = 1, n do
    local x = i * i + (i ~ 5) - i // 3
    total = total + (x % 7) * i
  end
end
run(600000)
print(total)
