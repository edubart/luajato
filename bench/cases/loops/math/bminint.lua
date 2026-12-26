-- train bits loop
-- edit-distance style row update with integer min
local min = math.min
local row = {}
for i = 1, 400 do row[i] = i end
local function run(reps)
  local s = 0
  for r = 1, reps do
    local left = r
    for i = 2, 400 do
      local d = min(left + 1, row[i] + 1, row[i - 1] + ((i * r) & 1))
      row[i] = d % 1000; left = d
    end
    s = s + left
  end
  return s
end
print(run(1000))
