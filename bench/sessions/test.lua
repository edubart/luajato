-- sessions/test.lua [DIR]: validate the sessions measured into DIR (default
-- .build/sessions) and exercise the failure paths with deliberate one-field
-- corruptions. No benchmark executable is needed.
local root = (arg[0]:match("^(.*)/") or ".") .. "/"
local pair = dofile(root .. "results.lua")
local directory = (arg[1] or root .. "../.build/sessions") .. "/"
local control = directory .. "control.tsv"
local primary = directory .. "sessions.tsv"
local a, b = pair(primary, control)
local scenario, engine = a.scenarios[1], a.engines[1]
assert(#a.rows[scenario][engine][1].steady == a.windows)
assert(#b.rows[scenario][engine][1].repeat2 == a.windows)
assert(a.answers.storefront[1].steady == a.answers.storefront[1]["return"])
local function reject(data, reason)
  assert(data ~= a.raw, "unchanged test fixture")
  local path = os.tmpname()
  local f = assert(io.open(path, "w"))
  assert(f:write(data))
  assert(f:close())
  local ok, err = pcall(pair, path, control)
  assert(os.remove(path))
  assert(not ok and tostring(err):find(reason, 1, true), tostring(err))
end
reject(a.raw:gsub("# passed=[^\n]+\n", ""), "invalid session totals")
reject(a.raw:gsub("(# qlua )", "%1other ", 1), "different executable")
reject(
  a.raw:gsub("(# suite )%x+", function(p)
    return p .. ("0"):rep(64)
  end, 1),
  "mismatched session control"
)
reject(a.raw:gsub("(\t1\t)%d+\tsteady\t", "%10\tsteady\t", 1), "invalid session row")
reject(a.raw:gsub("(\t%d+\t)%d+,", "%1", 1), "missing session windows")
reject(a.raw:gsub("(\t%d+\t)%d+,", "%10,", 1), "invalid session window")
reject(
  a.raw:gsub("(\t%d+\t%d+,[%d,]+\t)(%d+)", function(p, x)
    return p .. ((x + 1) % 2147483647)
  end, 1),
  "session output disagreement"
)
print("Paired session validation passed.")
