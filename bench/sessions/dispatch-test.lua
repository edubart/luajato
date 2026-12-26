local root = (arg[0]:match("^(.*)/") or ".") .. "/"
-- dispatch-test.lua [DIR]: checks the replay measured into DIR (default .build/sessions)
local results = (arg[1] or root .. "../.build/sessions") .. "/"
local a, b =
  dofile(root .. "results.lua")(results .. "sessions.tsv", results .. "control.tsv")
local parse = dofile(root .. "dispatch-results.lua")
local d = parse(results .. "dispatch.tsv", a, nil, b)
for _, e in ipairs(d.engines) do
  for _, arm in ipairs(d.arms) do
    local t = d.rows[e][arm]
    assert(#t == a.rounds)
    for _, v in ipairs(t) do
      assert(v > 0 and (arm ~= "steady" or v == 1))
    end
  end
end
local function reject(raw, reason)
  local path = os.tmpname()
  local f = assert(io.open(path, "w"))
  assert(f:write(raw))
  assert(f:close())
  local ok, err = pcall(parse, path, a, nil, b)
  assert(os.remove(path))
  assert(not ok and tostring(err):find(reason, 1, true), tostring(err))
end
reject(d.raw:gsub("# passed=[^\n]+\n", ""), "incomplete dispatch")
reject(d.raw:gsub("# qlua ", "# other ", 1), "different dispatch executable")
reject(d.raw:gsub("(\tsteady\t)%d+", "%10", 1), "nonpositive dispatch")
reject(d.raw:gsub("(\t)%d+,", "%100,", 1), "answers differ")
print("Dispatch experiment checks passed.")
