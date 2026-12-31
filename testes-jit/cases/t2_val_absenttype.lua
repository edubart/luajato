-- One instruction reads a field that tables inherit, and then items: what a failed check of the
-- field saw (that the table itself does not have it) is no type for an item.  Results are right
-- with it, too, but a check fails for each and one more region is compiled (t2.val.absent)
-- threshold: 64
-- decide: compiled 8, rejected
local function get (t, k) return t[k] end
local function run (n, objs, items)
  local fields, there = 0, 0
  local gives = coroutine.wrap(function (i)  -- (nothing is known of the table that it gives)
    while true do i = coroutine.yield(1, objs[i % 6 + 1].n) end
  end)
  for i = 1, n do
    do local _, t = gives(i); if get(t, "a") then fields = fields + 1 end end
    if items then
      local w = get(items, i % 8 + 1)
      if w == nil then there = there - 1 end
      if w then there = there + #type(w) end
    end
  end
  return fields, there
end
local function objects (new) local t = {} for i = 1, 6 do t[i] = {n = new(i)} end return t end
local class = {__index = {a = 7}}
local items = {{}, {}, {}, {}, {}, {}, {}, {}}
print(run(150, objects(function (i) return i % 5 == 0 and {z = 1} or setmetatable({z = 1}, class) end), items))
print(run(300, objects(function (i) return {a = i % 2 == 0} end)))
print(run(600, objects(function (i) return {a = i % 3 == 0 and i % 2 == 0 or i + 0.5} end), items))
