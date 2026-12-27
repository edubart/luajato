-- memory runs out inside of an inlined pcall: this one catches the error, not one around
-- it, so that exits there make no table of what it called (needs the ltests build's 'T')
-- mutate: t2.pcall.inner
collectgarbage("stop")
local limit = T and T.alloccount or math.abs
local pcall, unlimited = pcall, 1 << 30

local function f (q, o, i)
  local t = {i, o}  -- (it is made before the next one needs memory)
  q.n = i; q.k = {i, i}
  return t[1]
end

local function loop (q, n, l)
  for i = 1, n do
    local o = {i}
    limit(l)
    pcall(f, q, o, i)
    limit(unlimited)
    if o[1] ~= i then return "o is lost" end
  end
  return "ok"
end

local q = {n = 0, k = {}}
for i = 1, 5 do loop(q, 100, unlimited) end
for n = 0, 6 do
  local ok, msg = pcall(loop, q, 20, n)
  limit(unlimited)
  print(n, ok, msg)
end
print(q.n, q.k[2])
