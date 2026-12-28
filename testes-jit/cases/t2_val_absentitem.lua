-- One instruction reads fields that tables inherit and items: when a check of the field met
-- one that was only inherited, the item (nil, too) was no nil: neither equal to it nor false.
local function get (t, k) return t[k] end
local function run (get, n, objs, items, from)
  local s, equal, istrue = 0, 0, 0
  local gives = coroutine.wrap(function (i)  -- (nothing is known of the table that it gives)
    while true do i = coroutine.yield(1, objs[i % 6 + 1].n) end
  end)
  for i = 1, n do
    do local _, t = gives(i); local v = get(t, "a"); if v then s = s + v end end
    do local x, y = i + 0.5, i + 1.5; s = s + x - y end
    if i >= from and i % 3 == 0 then
      local w = get(items, i % 8 + 1)
      if w == nil then equal = equal + 1 end
      if w then istrue = istrue + 1 end
    end
  end
  return s, equal, istrue
end
local items = {1, 2, 3, 4, 5, 6, 7, 8}
for i = 1, 8 do items[i] = nil end
local class = {__index = {b = 1, a = 7}}
local function inherit () return setmetatable({z = 1, y = 2}, class) end
local function objects (new)
  local t = {}
  for i = 1, 6 do t[i] = {n = new(i)} end
  return t
end
for _ = 1, 2 do
  local run = load(string.dump(run))  -- (one that has learned nothing)
  run(get, 3000, objects(inherit), items, 1e9)
  run(get, 3000, objects(function (i) return i % 2 == 0 and {a = i} or {z = 1, y = 1, a = i} end), items, 1e9)
  run(get, 3000, objects(function (i) return {a = i} end), items, 1e9)
  print(run(get, 3000, objects(function (i) return i > 1 and inherit() or {a = 1} end), items, 1))
end
