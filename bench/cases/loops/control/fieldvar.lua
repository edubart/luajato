-- train loop
-- struct of arrays, the field name in a variable
local P = {x = {}, y = {}, z = {}}
for _, f in ipairs{"x", "y", "z"} do for i = 1, 64 do P[f][i] = i * 0.5 end end
local axis = {"x", "y", "z"}
local function run(reps)
  local e, m = 0.0, 0.0
  for r = 1, reps do
    for a = 1, 3 do
      local f = axis[a]
      for i = 1, 4 do
        local v = P[f][i]
        e = e + v * v; m = m + v * 0.5
      end
    end
  end
  return e .. " " .. m
end
print(run(75000))
