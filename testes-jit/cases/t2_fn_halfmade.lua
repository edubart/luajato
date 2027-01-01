-- A closure whose upvalue could not be made, as there was no memory, stays in a dead slot: a
-- region that is compiled next is not made for it.  (Only the ltests build's 'T' refuses memory)
local room = T and T.alloccount or type
collectgarbage "stop"
for at = 1, 140 do
  local f = load [[return function (m, off, room)
    local r = 0
    for i = 1, m do
      if off then room(1) end
      local g = function () return i end
      r = r + g()
      if off then room() end
    end
    return r
  end]]()
  local r = 0
  for i = 1, at + 3 do
    local ok, v = pcall(f, 1, T and i == at, room)
    if T then T.alloccount() end
    r = r + (ok and v or 1)
  end
  assert(r == at + 3)
end
print "end"
