-- regions read and store such keys: the first version learns it from a check
-- decide: rejected 0; entries 20; deopts 3;
local t, u = {[0.5] = 1, [1.5] = 2}, {}
for i = 1, 5000 do
  local k = i % 2 + 0.5
  t[k] = t[k] + 1
  u[i % 100 / 8] = i
end
print(t[0.5], t[1.5], u[0.125])
