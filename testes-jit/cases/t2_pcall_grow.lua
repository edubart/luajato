-- A table from before a 'pcall' gets fields in it, for which there is no memory: 'pcall' gives
-- false, also if the region leaves there.  (Only the ltests build's 'T' refuses memory)
local acc, box = {0, 0}, {}
local function f (t, i, v)
  t.a = i; t.b = i
  acc[1] = i
  local x = box[i & 3]
  acc[2] = x + v
  return x
end
local function run (n)
  local s = 0
  for i = 1, n do
    local t = {}
    if pcall(f, t, i, 2) then s = s + t.a end
  end
  return s
end
collectgarbage "stop"
for i = 0, 3 do box[i] = 1 end
for _ = 1, 300 do pcall(run, 20) end
box[3] = 0.5
for k = 0, 9 do  -- (requests that are granted)
  acc[1] = 0
  if T then T.alloccount(k) end
  local ok, s = pcall(run, 3)
  if T then T.alloccount() end
  assert(ok or acc[1] < 3)  -- (what the last turn did in f is there: it got its table)
end
print "end"
