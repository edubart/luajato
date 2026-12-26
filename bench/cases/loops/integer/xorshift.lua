-- train 55 loop
-- random numbers with shifts and xor, scaled to a float
local function run(n)
  local x, sum, odd = 88172645463325252, 0.0, 0
  for i = 1, n do
    x = x ~ (x << 13)
    x = x ~ (x >> 7)
    x = x ~ (x << 17)
    sum = sum + (x >> 11) * (1.0 / (1 << 53))
    odd = odd + (x & 1)
  end
  return string.format("%.6f %d", sum, odd)
end
print(run(1000000))
