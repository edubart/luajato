-- Freeze a stratified panel using ONLY stock Lua timings of a reference run.
-- Keep this list for later comparisons regardless of which engine improves.
local r = dofile("report/results.lua")(assert(arg[1]))
local selected, cheapest, areas = {}, {}, {}
math.randomseed(20261226, 0)
for _, id in ipairs(r.ids) do
  local area = id:match("^(.-/.-)/")
  local u = assert(r.rows[id].data.stock).warm
  if not cheapest[area] then
    table.insert(areas, area)
  end
  if not cheapest[area] or u < cheapest[area].cost then
    cheapest[area] = { cost = u, id = id }
  end
  if u <= 0.0008 then
    local key = math.random()
    if not selected[area] or key < selected[area].key then
      selected[area] = { key = key, id = id }
    end
  end
end
for _, area in ipairs(areas) do
  if selected[area] then
    print("long", selected[area].id)
  else
    print("short", cheapest[area].id)
  end
end
