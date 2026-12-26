-- Load and validate a pair of complete measurements without local binaries.
-- Return CPU microseconds per request averaged over each fixed window.
local scenarios = { "checkout", "simulation", "storefront", "inventory" }
local phases = {
  sessions = { "steady", "surge", "mixed", "return" },
  control = { "steady", "repeat2", "repeat3", "return" },
}
local header = "scenario\tengine\tround\tseed\tphase\tcpu\trequests_per_window\twindows_us\tresult"
local stride = 48271
for _ = 1, 20 do
  stride = stride * stride % 2147483647
end
local function read(path, arm, main)
  local f <close> = assert(io.open(path))
  local raw = f:read("a")
  assert(not raw:find("<", 1, true), "invalid session data")
  local line = raw:gmatch("([^\n]*)\n")
  local stamp = assert(line())
  assert(stamp:match("^# %d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ .+$"), "missing session date")
  local suite = assert(line():match("^# suite (%x+)$"))
  assert(#suite == 64, "invalid session suite")
  local engines, metadata, seen = {}, { stamp, suite }, {}
  local row = line()
  for _, e in ipairs({ "qlua", "stock", "luajit", "pgo" }) do
    if e == "pgo" and row:match("^# sessions=") then
      break
    end
    local fingerprint = row:match("^# " .. e .. " .+ (%x+)$")
    assert(
      fingerprint and #fingerprint == 64 and not seen[fingerprint],
      "invalid session executable " .. e
    )
    if main then
      assert(main.raw:find("\n" .. row .. "\n", 1, true), "different executable for session " .. e)
    end
    engines[#engines + 1], metadata[#metadata + 1], seen[fingerprint] = e, row, true
    row = line()
  end
  local r, s, w, n, cpu, list = row:match(
    "^# sessions=1 arm="
      .. arm
      .. " rounds=(%d+) seed=(%d+) windows=(%d+) requests=(%d+) cpu=(%S+) engines=(%S+)$"
  )
  assert(
    r and list == table.concat(engines, ",") and (cpu == "-" or cpu:match("^%d+$")),
    "invalid session protocol"
  )
  local rounds, seed, windows, requests = tonumber(r), tonumber(s), tonumber(w), tonumber(n)
  assert(
    rounds >= 1
      and rounds <= 1000
      and seed >= 1
      and seed <= 2147483646
      and windows >= 8
      and windows <= 128
      and (requests == 8 or requests == 32),
    "invalid session bounds"
  )
  metadata[#metadata + 1] = row:gsub("arm=%w+ ", "")
  assert(line() == header, "missing session columns")
  local rows, answers, seeds = {}, {}, {}
  local input = seed
  for k = 1, rounds do
    seeds[k] = input
    input = input * stride % 2147483647
  end
  for _, name in ipairs(scenarios) do
    rows[name], answers[name] = {}, {}
    for _, e in ipairs(engines) do
      rows[name][e] = {}
    end
  end
  local count = rounds * #scenarios * #engines * 4
  local process
  for i = 1, count do
    local data = assert(line(), "truncated session run")
    local name, e, k, actual, p, pin, batch, values, result =
      data:match("^([a-z]+)\t([a-z]+)\t(%d+)\t(%d+)\t(%w+)\t(%S+)\t(%d+)\t([%d,]+)\t(%d+)$")
    k = tonumber(k)
    if i % 4 == 1 then
      process = { name, e, k }
    end
    assert(
      rows[name]
        and rows[name][e]
        and process[1] == name
        and process[2] == e
        and process[3] == k
        and k
        and k >= 1
        and k <= rounds
        and tonumber(actual) == seeds[k]
        and pin == cpu
        and batch == n
        and tonumber(result) < 2147483647
        and p == phases[arm][(i - 1) % 4 + 1],
      "invalid session row " .. i
    )
    local a = rows[name][e]
    a[k] = a[k] or {}
    assert(not a[k][p], "duplicate session measurement")
    local times = {}
    for word in (values .. ","):gmatch("([^,]*),") do
      local us = math.tointeger(word)
      assert(us and us > 0, "invalid session window")
      times[#times + 1] = us / requests
    end
    assert(#times == windows, "missing session windows")
    a[k][p] = times
    local oracle = answers[name]
    oracle[k] = oracle[k] or {}
    assert(not oracle[k][p] or oracle[k][p] == result, "session output disagreement " .. name)
    oracle[k][p] = result
  end
  local footer = "# passed=" .. count .. " failed=0"
  assert(
    line() == footer and not line() and raw:sub(-#footer - 1) == footer .. "\n",
    "invalid session totals"
  )
  return {
    raw = raw,
    arm = arm,
    rounds = rounds,
    windows = windows,
    requests = requests,
    cpu = cpu,
    scenarios = scenarios,
    engines = engines,
    phases = phases[arm],
    rows = rows,
    seed = seed,
    seeds = seeds,
    answers = answers,
    metadata = table.concat(metadata, "\n"),
  }
end
return function(experiment, control, main)
  local a, b = read(experiment, "sessions", main), read(control, "control", main)
  assert(a.metadata == b.metadata, "mismatched session control")
  for _, name in ipairs(scenarios) do
    for i = 1, a.rounds do
      assert(
        a.answers[name][i].steady == b.answers[name][i].steady,
        "different starting response " .. name
      )
    end
  end
  return a, b
end
