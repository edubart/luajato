-- A new integer key goes into the node of the one that a loop over 'pairs' has just removed:
-- the next step does not find that one, which is an error
local function mk() local t = {}; for i = 1, 4 do t[i * 1000] = i end; return t end
local function g(t, d)
  local r = 0
  for k, v in pairs(t) do
    r = r + v
    if d then t[k] = nil; t[k + d] = v; d = nil end
  end
  return r
end
local function h(t, d)  -- (the same key again, with another value)
  local r = 0
  for k, v in pairs(t) do
    r = r + v
    if d then t[k] = nil; t[k] = v + 1; d = nil end
  end
  return r + t[1000] + t[2000] + t[3000] + t[4000]
end
local n, bad = 0, 0
for i = 1, 12000 do
  local ok, e = pcall(g, mk(), 3)
  if ok then n = n + 1
  elseif not e:find "invalid key to 'next'" then bad = bad + 1 end
end
print(n, bad)
for i = 1, 12000 do n = n + h(mk(), 3) end
print(n)
