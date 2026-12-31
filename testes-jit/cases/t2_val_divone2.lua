-- 'x // 1 | 0' in regions
-- decide: rejected 0; entries 1; deopts 0;
local n = 0
for i = 1, 5000 do n = n + (i * 0.25 // 1 | 0) end
print(n)
