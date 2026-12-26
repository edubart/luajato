-- train loop
-- plain script style: functions and constants are globals
G = 6.5
DT = 0.001
SOFT = 0.01
function accel(x) return -G * x / (x * x + SOFT) end
function step(n)
  local x, v = 1.0, 0.0
  for i = 1, n do
    v = v + accel(x) * DT
    x = x + v * DT
  end
  return x, v
end
print(string.format("%.9f %.9f", step(600000)))
