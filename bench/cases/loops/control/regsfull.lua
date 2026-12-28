-- train 55 loop
-- nested integer loops with more live integers than registers
local function run(n)
  local a, b, c, d, e, f = 1, 2, 3, 5, 7, 11
  for i = 1, n do
    for j = i, i + 7 do
      for k = 1, 5 do
        a = a + j * k; b = b + a - i; c = c + (b - k) % 17
        d = d + c * j; e = e + d - k; f = (f + e * i) % 1000003
      end
      a = a % 65537; b = b % 65539; d = d % 99991; e = e % 99989
    end
  end
  return a + b + c + d + e + f
end
print(run(15000))
