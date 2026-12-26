-- train 55 loop
-- integer arithmetic beside a call of a recursive function
local function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end
local function run(n)
  local s = 0
  for i = 1, n do
    local a, b, c = i * 2 + 1, i % 13, i // 7
    s = s + a * b - c * i + (a + i) % 17 + (b * i) % 19
    s = s + fib(i % 3)
  end
  return s
end
print(run(300000))
