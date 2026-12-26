-- train bits loop
-- bit fields kept in records
local R = {}
for i = 1, 256 do R[i] = {flags = i * 37, mask = 0xF0, n = 0} end
local function run(reps)
  local c = 0
  for r = 1, reps do
    for i = 1, 256 do
      local o = R[i]
      if o.flags & o.mask ~= 0 then c = c + (o.flags >> 4) end
      o.n = (o.n + 1) & 0xFF
    end
  end
  return c + R[3].n
end
print(run(3000))
