-- `assert(not t[k])` compiled when t[k] was there, and 'type' of what may be nil: the region
-- leaves where that is so, and is not left again and again
-- decide: deopts 9;
local function mark (t, k) assert(not t[k], "there"); t[k] = k end
local n = 0
for r = 1, 300 do
  local t = {}
  for i = 1, 40 do mark(t, i) end
  n = n + #t
end
print(n)
