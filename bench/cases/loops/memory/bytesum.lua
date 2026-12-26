-- train loop
-- checksum of a string with floats beside it
local byte = string.byte
local s = string.rep("0123456789abcdef", 60)
local function run(reps)
  local a, b, w = 1, 0, 0.0
  for r = 1, reps do
    for i = 1, 960 do
      local c = byte(s, i)
      a = (a + c) % 65521; b = (b + a) % 65521
      w = w * 0.5 + c * 0.25
    end
  end
  return a .. " " .. b .. " " .. string.format("%.6f", w)
end
print(run(600))
