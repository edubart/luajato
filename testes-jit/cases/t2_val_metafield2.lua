-- the region finds the '__metatable'
-- decide: rejected 0; entries 1; deopts 0;
local o = setmetatable({}, {__metatable = "locked"})
local n = 0
for i = 1, 5000 do if getmetatable(o) == "locked" then n = n + 1 end end
print(n)
