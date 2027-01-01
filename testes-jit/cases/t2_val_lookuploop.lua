-- A field that is found in another table each time, or not at all, is looked up before a loop
-- that changes nothing of that lookup, and in each turn of one that does: by the field, a new
-- one, the metatable, its '__index', a field of a table between, a call, or a name at run time.
local rawset, setmetatable = rawset, setmetatable
local names = {"tag", "other"}
local root, child, t, other
local function reset (phase)
  root = {}; child = setmetatable({}, {__index = root}); t = setmetatable({}, {__index = child})
  other = {tag = -7}
  if phase == 1 then root.tag = 10 elseif phase == 2 then child.tag = false
  elseif phase == 3 then t.tag = "7" elseif phase == 4 then t.tag = 2.5 end
end
local function add (s, v)
  if v == nil then return s + 1 elseif v == false then return s - 1 else return s + v end
end
local change = {
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) end return s end,
  function (t) local s, n = 0, {} for i = 1, 60 do s = add(s, t.tag) n.count = i n[i] = i end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then t.tag = i end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then child.tag = i end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then root.tag = nil end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then rawset(t, "tag", 4) end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then t[names[1]] = 5 end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then setmetatable(t, nil) end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag)
    if i == 31 then getmetatable(t).__index = other end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i == 31 then
    getmetatable(t).__index = function (_, k) return #k + i end end end return s end,
  function (t) local s = 0 for i = 1, 60 do s = add(s, t.tag) if i % 30 == 0 then collectgarbage("step") end end return s end,
  function (t) local s = 0 for i = 1, 8 do for j = 1, 8 do s = add(s, t.tag) end
    if i == 5 then t.tag = i end end return s end,
}
for k = 1, #change do
  local f, out = change[k], {}
  for round = 0, 199 do
    reset(round % 5)
    local s = f(t)
    if round < 5 or round >= 195 then out[#out + 1] = s end
  end
  print(k, table.concat(out, " "))
end
-- a long name, stored by way of another string
local long = ("x"):rep(50)
local function longs (t, key)
  local s = 0
  for i = 1, 60 do
    s = add(s, t.xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx)
    if i == 31 then t[key] = i end
  end
  return s
end
local out = {}
for round = 1, 200 do
  reset(0)
  if round % 3 == 0 then root[long] = 3 elseif round % 3 == 1 then child[long] = false end
  out[round % 6 + 1] = longs(t, ("x"):rep(50))
end
print(table.concat(out, " "))
-- never read, by a loop without a turn or a way that is not taken
local function never (t, n, yes)
  local s = 0
  for i = 1, n do if yes then s = add(s, t.tag) end s = s + i end
  return s
end
local loud = setmetatable({}, {__index = function () print("called") return 1 end})
for round = 1, 200 do reset(round % 5) never(t, 9, true) end
print(never(loud, 0, true), never(loud, 9, false), never(loud, 1, true))
