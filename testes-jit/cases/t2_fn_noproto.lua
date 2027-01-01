-- A function that could not be loaded, as there was no memory, stays without its code in a dead
-- slot: a region that is compiled next is not made for it.  (Only the ltests build's 'T' refuses
-- memory)
local name = os.tmpname()
local h = assert(io.open(name, "wb"))
h:write(string.dump(function (a) return a + 1 end, true))
h:close()
local fs = {}
for i = 1, 4 do fs[i] = function (x) return x + i end end
local wrap = coroutine.wrap(function ()
  local n = 0
  while true do n = n + 1; coroutine.yield(fs[n % 4 + 1]) end
end)
local room = T and T.alloccount or function () end
for at = 1, 3 do
  local run = load [[local wrap, room, name, at = ...
    local r = 0
    for i = 1, 1000 do
      do
        local a, b, c, d = i, i, i, i
        local g = wrap()
        r = r + g(a) + b - c + d
      end
      do
        room(at)
        local x, y = loadfile(name)
        room()
      end
    end
    return r]]
  assert(run(wrap, room, name, at) == 1000 * 1001 + 2500)
end
os.remove(name)
print "end"
