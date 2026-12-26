-- Run from the suite root to refresh just the generated part of CATALOG.md.
local f = assert(io.open("CATALOG.md"))
local intro = f:read("a"):match("^(.-)\n## Complete index\n") or ""
f:close()
if intro == "" then
  f = assert(io.open("CATALOG.md"))
  intro = f:read("a")
  f:close()
end
local t = { (intro:gsub("%s+$", "")) }
t[2] = "\n## Complete index\n"
local all = dofile("catalog.lua")
assert(#all + 4 <= 1000, "combined primary and session workload count exceeds 1,000")
local holdout, evaluation, modern, areas, groups = 0, 0, 0, {}, {}
for _, c in ipairs(all) do
  local area = c.id:match("^(.+)/")
  if not groups[area] then
    areas[#areas + 1] = area
    groups[area] = { train = {}, holdout = {}, evaluation = {} }
  end
  local items = groups[area][c.split]
  items[#items + 1] = ("[`%s`](%s)%s"):format(
    c.name,
    c.file,
    c.modern and "⁵" or c.bits and "ᵇ" or ""
  )
  if c.modern then
    modern = modern + 1
  end
  if c.split == "evaluation" then
    evaluation = evaluation + 1
  elseif c.split == "holdout" then
    holdout = holdout + 1
  end
end
t[#t + 1] = ("%d cases across %d areas. %d training, %d development holdout and %d evaluation cases. The superscript ⁵ marks %d Lua 5.5 cases. Cases with ᵇ also run on LuaJIT builds supporting bitwise operator syntax. Each link opens the source for that workload.\n"):format(
  #all,
  #areas,
  #all - holdout - evaluation,
  holdout,
  evaluation,
  modern
)
local last
for _, area in ipairs(areas) do
  local category, part = area:match("^(.+)/(.+)$")
  if category ~= last then
    t[#t + 1] = "### " .. category .. "\n"
    last = category
  end
  local g = groups[area]
  t[#t + 1] = ("**%s** (%d)\n"):format(part, #g.train + #g.holdout + #g.evaluation)
  for _, split in ipairs({ "train", "holdout", "evaluation" }) do
    if #g[split] > 0 then
      t[#t + 1] = ("- %s — %s"):format(split, table.concat(g[split], ", "))
    end
  end
  t[#t + 1] = ""
end
local text = table.concat(t, "\n")
if arg[1] == "--check" then
  local file <close> = assert(io.open("CATALOG.md"))
  assert(file:read("a") == text, "stale index, run lua5.5 tools/index.lua")
  for path in text:gmatch("%]%(([^%)]+)%)") do
    if not path:match("^https?://") then
      local linked <close> = assert(io.open(path))
    end
  end
  local files = assert(io.popen("find licenses -type f"))
  for path in files:lines() do
    assert(text:find("(" .. path .. ")", 1, true), "uncatalogued license " .. path)
  end
  assert(files:close())
else
  assert(not arg[1], "usage: lua5.5 tools/index.lua [--check]")
  local out <close> = assert(io.open("CATALOG.md", "w"))
  assert(out:write(text))
end
