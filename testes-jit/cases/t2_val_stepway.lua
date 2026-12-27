-- the step of a counted loop is a constant on one of two ways ('vconststep')
-- decide: deopts 0;
-- threshold: 3
local function sum (n, down)
  local s = 0
  for i = down and n or 1, down and 1 or n, down and -1 or 1 do s = s * 3 + i end
  return s
end

local function odd (n, by)
  local s = 0
  for i = 1, n, by and 2 or 3 do s = s + i end
  return s
end

for k = 1, 30 do
  io.write(sum(40 + k, true), " ", odd(300 + k, true), "\n")
end
