-- Top-level cases live exactly two directories below cases/. Library code
-- lives deeper, so discovery never has to load a dependency or run a test.
local catalog, seen = {}, {}
local files = assert(io.popen("find cases -mindepth 3 -maxdepth 3 -type f -name '*.lua'"))
for path in files:lines() do
  local area, stem = path:match("^cases/([%w_]+/[%w_]+)/([%w_%-]+)%.lua$")
  assert(area, "bad case path " .. path)
  local file <close> = assert(io.open(path))
  local header = file:read("l")
  local split, flags = header:match("^%-%- (%a+)%s*(.*)$")
  assert(split == "train" or split == "holdout" or split == "evaluation", "bad header in " .. path)
  local rest, modern = flags:gsub("^55%s*", "")
  local kindflags, bits = rest:gsub("^bits%s*", "")
  assert(modern + bits <= 1, "conflicting compatibility flags")
  local kind, size = kindflags:match("^(%a*)%s*(%d*)$")
  assert(
    kind == "" or kind == "program" or kind == "loop" or kind == "awfy" or kind == "sunspider",
    "bad kind in " .. path
  )
  assert((kind == "program" or kind == "awfy") == (size ~= ""), "bad size in " .. path)
  local profiles, moved = {}, {}
  local function add(name)
    local id = area .. "/" .. name
    assert(not seen[id], "duplicate case " .. id)
    seen[id] = true
    catalog[#catalog + 1] = {
      id = id,
      file = path,
      name = name,
      size = size,
      kind = kind,
      split = moved[name] and "train" or split,
      modern = (modern > 0),
      bits = bits > 0,
      inputs = profiles[name],
    }
  end
  if kind == "" then
    local n = #catalog
    for line in file:lines() do
      local names = line:match("^%-%- profiles: (.+)")
      if names then
        for k in names:gmatch("[%w_]+") do
          profiles[k] = true
        end
      end
      local tuned = line:match("^%-%- train: (.+)") -- cases that guided a change
      if tuned then
        for k in tuned:gmatch("[%w_]+") do
          moved[k] = true
        end
      end
      local name = line:match("^function M%.([a-z0-9_]+)%(%s*%)")
      if name then
        add(name)
      end
    end
    assert(n < #catalog, "no cases in " .. path)
    for k in pairs(moved) do
      assert(seen[area .. "/" .. k], "no case " .. k .. " in " .. path)
    end
  else
    add(stem)
  end
end
assert(files:close())
assert(#catalog > 0 and #catalog <= 1000, "invalid benchmark count")
table.sort(catalog, function(a, b)
  return a.id < b.id
end)
return catalog
