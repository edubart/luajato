-- the region has the functions that these 'pcall' call in it
-- decide: rejected 0; entries 6; deopts 0;
local function add (a, b) return a + b, a end
local function safe (f, ...) return pcall(f, ...) end
local function try (ok, ...) if ok then return ... end return nil, ... end
local n = 0
for i = 1, 5000 do
  local ok, v = safe(add, i, 1)
  n = n + v + select(2, pcall(add, i, 2)) + try(pcall(add, i, 3))
end
print(n)
