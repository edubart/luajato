-- train loop
-- a ring buffer indexed modulo its length
local buf = {}
for i = 1, 64 do buf[i] = i * 0.5 end
local function run(n)
  local y = 0.0
  for i = 1, n do
    local k = i % #buf + 1
    y = y * 0.5 + buf[k]
    buf[k] = y * 0.25 + 1.0
  end
  return string.format("%.9f", y)
end
print(run(1000000))
