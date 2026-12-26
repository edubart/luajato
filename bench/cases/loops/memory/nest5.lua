-- train bits loop
-- five nested loops, every index used in the innermost
local function run(n)
  local s, c = 0.0, 0
  for a = 1, n do for b = 1, 6 do for d = 1, 6 do for e = 1, 6 do for f = 1, 6 do
    s = s + (a - b) * (d - e) * 0.5 + f
    c = c + ((a * b + d) ~ (e * f))
  end end end end end
  return s .. " " .. c
end
print(run(1000))
