-- a function is dropped after a region has inlined it, and at the next exit there is no room for
-- the table that it left unmade before a collection: its template and names are there all the
-- same (only the ltests build's 'T' makes room scarce)
-- mutate: t2.inl.hold
local total = T and T.totalmem or function () return 0 end
local source = "return function (x) return {first = x, second = x} end"

-- it leaves the region with 'o' unmade, at an item of another type.  (With two constants: the
-- ltests build has other instructions for more)
local body = [[
  local t, list, last = ...
  return function (n, at)
    local s = 0
    for i = 1, n do
      local new = t.new
      local o = new(i)
      new = nil
      s = s + o.first
      if i == at then t.new = nil end
      s = s + list[i] + o.first
      if i == at then last[1](o) end
      o = nil
    end
    return s
  end]]

for room = 0, 320, 16 do
  local t, list, kept = {new = load(source)()}, {}, nil
  for i = 1, 200 do list[i] = i end
  local function last (o)
    kept = o
    total(1 << 40)
    t.new = load(source)()
  end
  local loop = load(body)(t, list, {last})
  for i = 1, 20 do loop(200, -1) end
  list[50] = "50"
  collectgarbage(); collectgarbage("stop")
  for i = 1, 100 do Garbage = {i} end  -- (what makes room for the rest)
  total(total() + room)
  local s = loop(60, 50)
  total(1 << 40)
  collectgarbage("restart")
  print(room, s, kept.first, kept.second)
end
