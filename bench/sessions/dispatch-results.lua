-- Return ratios of each exposure's return/initial time to its same-seed
-- steady-only companion. Native has a separate companion with its own caller.
return function(path, a, main, b)
  local f <close> = assert(io.open(path))
  local raw = f:read("a")
  assert(not raw:find("<", 1, true), "invalid dispatch data")
  local line = raw:gmatch("([^\n]*)\n")
  assert(line():match("^# %d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$"), "missing dispatch timestamp")
  assert(line() == "# suite " .. a.raw:match("\n# suite (%x+)\n"), "different dispatch workloads")
  local source = line():match("^# driver (%x+)$")
  assert(source and #source == 64, "missing dispatch driver")
  local binary = a.raw:match("\n# qlua [^\n]+ (%x+)\n")
  assert(
    line() == "# qlua " .. binary
      and (not main or (main.raw or main):match("\n# qlua [^\n]+ (%x+)\n") == binary),
    "different dispatch executable"
  )
  assert(
    line() == ("# rounds=%d cpu=%s requests=%d"):format(a.rounds, a.cpu, a.windows * a.requests),
    "different dispatch protocol"
  )
  assert(
    line() == "engine\tround\tseed\tarm\tsteady_us\tsurge_us\tmixed_us\treturn_us\tresult",
    "incorrect dispatch columns"
  )
  local engines = { "qlua", "tier1", "off" }
  local arms = { "steady", "wide", "shared", "typed", "native" }
  local rows, checks = {}, {}
  for _, e in ipairs(engines) do
    rows[e] = { nativebase = {} }
    for _, arm in ipairs(arms) do
      rows[e][arm] = {}
    end
  end
  local count = #engines * (#arms + 1) * a.rounds
  for i = 1, count do
    local e, k, seed, arm, first, second, third, last, result =
      line():match("^(%w+)\t(%d+)\t(%d+)\t(%w+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+,%d+,%d+,%d+)$")
    k = tonumber(k)
    assert(
      rows[e] and rows[e][arm] and a.seeds[k] == tonumber(seed) and not rows[e][arm][k],
      "invalid dispatch row"
    )
    assert(
      math.min(tonumber(first), tonumber(second), tonumber(third), tonumber(last)) > 0,
      "nonpositive dispatch duration"
    )
    local steady = arm == "steady" or arm == "nativebase"
    local expected = a
    if steady then
      expected = b
    end
    if expected then
      local answers = {}
      for _, p in ipairs(expected.phases) do
        answers[#answers + 1] = expected.answers.simulation[k][p]
      end
      assert(table.concat(answers, ",") == result, "dispatch answers differ from session")
    end
    if steady then
      assert(not checks[k] or checks[k] == result, "inconsistent dispatch controls")
      checks[k] = result
    end
    rows[e][arm][k] = tonumber(last) / tonumber(first)
  end
  local footer = "# passed=" .. count .. " failed=0"
  assert(
    line() == footer and not line() and raw:sub(-#footer - 1) == footer .. "\n",
    "incomplete dispatch data"
  )
  for _, e in ipairs(engines) do
    local t = rows[e]
    for k = 1, a.rounds do
      local base = t.steady[k]
      for _, arm in ipairs(arms) do
        t[arm][k] = t[arm][k] / (arm == "native" and t.nativebase[k] or base)
      end
    end
    t.nativebase = nil
  end
  return { raw = raw, rows = rows, engines = engines, arms = arms }
end
