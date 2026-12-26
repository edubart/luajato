-- train bits loop
-- arrays of booleans and strings read next to numbers
local N = 2000
local on, kind, w = {}, {}, {}
for i = 1, N do on[i] = i % 3 ~= 0; kind[i] = i % 5 == 0 and "a" or "b"; w[i] = i * 0.5 end
local function run(reps)
  local s, ca, k = 0.0, 0, 0
  for r = 1, reps do
    for i = 1, N do
      if on[i] then s = s + w[i] * 0.25; k = k + i end
      if kind[i] == "a" then ca = ca + i else k = k ~ i end
    end
  end
  return s .. " " .. ca .. " " .. k
end
print(run(400))
