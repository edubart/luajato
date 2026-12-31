-- the region has the functions that these 'xpcall' call in it
-- decide: rejected 0; entries 5; deopts 0;
local function add (a, b) return a + b, a end
local function handler (m) return m end
local function safe (f, ...) return xpcall(f, handler, ...) end
local n = 0
for i = 1, 5000 do
  local ok, v = safe(add, i, 1)
  local ok2, v2 = xpcall(add, debug.traceback, i, 2)
  n = n + v + v2 + select(2, xpcall(add, print, i, 3))
end
print(n)
