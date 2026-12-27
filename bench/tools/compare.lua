-- Compare two completed timing runs. Usage and status codes are available via --help.
local loadResults = dofile((arg[0]:match("^(.*/)") or "") .. "../report/results.lua")
local usage = [[
lua5.5 tools/compare.lua BASE.tsv NEW.tsv [options] > comparison.md
  --engine NAME   engine measured in both runs (default luajato)
  --metric NAME   warm (default), early or first
  --match PATTERN Lua pattern on category/area/name
  --split NAME    train, holdout, evaluation or all (default all)
  --budget PCT    time increase allowed per case (default 5)
  --limit N       show the largest N changes in each direction (default 20, 0 for all)
                  the gate always lists every confirmed regression
  --gate          exit 1 on regressions beyond budget using simultaneous 95% bounds
Exit 0 for a report or a passing gate, 2 for invalid runs or insufficient gate evidence.]]
local function options()
  if not arg[1] or not arg[2] then
    error(usage)
  end
  local opts =
    { engine = "luajato", metric = "warm", split = "all", match = "", budget = 5, limit = 20, gate = false }
  local i = 3
  while i <= #arg do
    local k = arg[i]:match("^%-%-(%w+)$")
    assert(opts[k] ~= nil, "unknown option " .. arg[i])
    if k == "gate" then
      opts.gate = true
    else
      local v = assert(arg[i + 1], "missing value for " .. arg[i])
      if k == "limit" then
        v = math.tointeger(v)
        assert(v and v >= 0, "expected a nonnegative --limit")
      elseif k == "budget" then
        v = tonumber(v)
        assert(v and v >= 0 and v < math.huge, "expected a nonnegative --budget")
      end
      opts[k] = v
      i = i + 1
    end
    i = i + 1
  end
  assert(({ warm = true, early = true, first = true })[opts.metric], "unknown metric")
  assert(
    ({ all = true, holdout = true, train = true, evaluation = true })[opts.split],
    "unknown split"
  )
  return opts
end

-- For n independent samples and a population median m, the probability that
-- X[k] exceeds m is at most P(Binomial(n,1/2) < k). The upper tail is symmetric.
-- Evaluate the cumulative probability as the last term times a multiplier,
-- avoiding the underflow of 2^-n in long runs.
local function rank(n, tail)
  local logTerm, multiplier = -n * math.log(2), 1
  for i = 0, n // 2 do
    if i > 0 then
      local ratio = (n - i + 1) / i
      logTerm = logTerm + math.log(ratio)
      multiplier = 1 + multiplier / ratio
    end
    if logTerm + math.log(multiplier) > math.log(tail) then
      return i
    end
  end
  return 0
end
local function bounds(d, metric, k)
  local a = {}
  for i, warm in ipairs(d.samples) do
    if metric == "first" then
      a[i] = d.firstSamples[i]
    elseif metric == "early" and d.series[i] then
      a[i] = d.series[i][1]
    else
      a[i] = warm
    end
  end
  table.sort(a)
  return a[k], a[#a + 1 - k]
end

local function metadata(run, engine)
  local m = {}
  for _, h in ipairs(run.headers) do
    if h:match("^rounds=") then
      for key, value in h:gmatch("(%w+)=([^ ]*)") do
        m[key] = value
      end
    end
    m.host = m.host or h:match("^%d%d%d%d%-%d%d%-%d%dT%S+ (.+)")
    m.threshold = m.threshold or h:match("^threshold (%d+)$")
    m.driver = m.driver or h:match("^driver (%x+)$")
    m.binary = m.binary or h:match("^" .. engine .. " .+ (%x+)$")
  end
  return m
end

local function compare(opts)
  local engine, metric = opts.engine, opts.metric
  local base, new = loadResults(arg[1], engine), loadResults(arg[2], engine)
  local a, b = metadata(base, engine), metadata(new, engine)
  assert(base.suite and new.suite, "missing suite fingerprint")
  assert(
    base.suite == new.suite,
    "different suite fingerprints, rerun both builds on the same suite"
  )
  assert((base.batches == 1) == (new.batches == 1), "different timing protocols")
  assert(
    base.batches == new.batches and base.calls == new.calls,
    "different batch or call schedules"
  )
  assert(
    base.input == new.input and base.data == new.data,
    "different input profiles or data seeds"
  )
  assert(base.calls > 0 or (a.ms and a.ms == b.ms), "missing or different calibration targets")
  if engine ~= "stock" and engine ~= "luajit" then
    assert(a.threshold == b.threshold, "different JIT thresholds")
  end
  local warnings = {}
  local function warn(msg)
    if opts.gate then
      error("Cannot evaluate the gate. " .. msg)
    end
    warnings[#warnings + 1] = msg
  end
  if not a.host or not b.host then
    warn("Missing host metadata.")
  elseif a.host ~= b.host then
    warn("Host descriptions differ.")
  end
  if a.driver ~= b.driver then
    warn("Driver fingerprints differ.")
  end
  if a.jobs ~= b.jobs or a.cpus ~= b.cpus then
    warn("Worker counts or CPU lists differ.")
  end
  if a.engines ~= b.engines then
    warn("Engine lists or ordering differ.")
  end

  local function selected(run, id)
    local row = run.rows[id]
    if row and (opts.split == "all" or row.split == opts.split) and id:match(opts.match) then
      return row.data[engine]
    end
  end
  local records = {}
  local lost, gained, unresolved, moved = 0, 0, 0, 0
  for _, id in ipairs(base.ids) do
    local x, y = selected(base, id), selected(new, id)
    if x and y then
      local oldRow, newRow = base.rows[id], new.rows[id]
      assert(oldRow.split == newRow.split, "different training split for " .. id)
      if oldRow.cpu ~= newRow.cpu then
        moved = moved + 1
      end
      if x[metric] <= 0 or y[metric] <= 0 then
        unresolved = unresolved + 1
      else
        records[#records + 1] = { id = id, old = x, new = y, ratio = y[metric] / x[metric] }
      end
    elseif x then
      lost = lost + 1
    end
  end
  for _, id in ipairs(new.ids) do
    if selected(new, id) and not selected(base, id) then
      gained = gained + 1
    end
  end
  local count = #records
  assert(count > 0, "no matched cases with positive median times")
  if lost + gained > 0 then
    warn(("%d baseline-only and %d new-only cases excluded."):format(lost, gained))
  end
  if moved > 0 then
    warn(("%d cases changed CPU assignment."):format(moved))
  end
  if unresolved > 0 then
    warn(("%d zero-median cases below timer resolution excluded."):format(unresolved))
  end

  -- Cover two tails for each of the two medians. In gate mode, also protect
  -- the family of selected comparisons, including those hidden by --limit.
  local tail = 0.05 / (4 * (opts.gate and count or 1))
  local minimum = math.ceil(-math.log(tail) / math.log(2))
  local k1, k2 = rank(base.rounds, tail), rank(new.rounds, tail)
  local enough = k1 > 0 and k2 > 0
  if not enough then
    warn(("Use at least %d rounds per run for finite bounds."):format(minimum))
  end
  local budget = opts.budget / 100
  local stats = { slower = 0, faster = 0, exceeded = 0, improved = 0, sum = 0 }
  local categories, names = {}, {}
  local function percent(r)
    if r == math.huge then
      return "unbounded"
    end
    return ("%+.2f%%"):format(100 * (r - 1))
  end
  for _, r in ipairs(records) do
    local name = r.id:match("^([^/]+)/")
    if not categories[name] then
      names[#names + 1] = name
      categories[name] = { sum = 0, count = 0, slower = 0, faster = 0 }
    end
    local cat = categories[name]
    cat.sum = cat.sum + math.log(r.ratio)
    cat.count = cat.count + 1
    stats.sum = stats.sum + math.log(r.ratio)
    r.interval = "—"
    r.verdict = "within budget"
    if r.ratio > 1 + budget then
      stats.exceeded = stats.exceeded + 1
      r.verdict = "check slowdown"
    elseif r.ratio < 1 - budget then
      stats.improved = stats.improved + 1
      r.verdict = "check gain"
    end
    if enough then
      local l1, h1 = bounds(r.old, metric, k1)
      local l2, h2 = bounds(r.new, metric, k2)
      local low, high = l2 / h1, h2 / l1
      r.interval = percent(low) .. " to " .. percent(high)
      if low > 1 + budget then
        stats.slower = stats.slower + 1
        cat.slower = cat.slower + 1
        r.regression = true
        r.verdict = "**regression**"
      elseif high < 1 - budget then
        stats.faster = stats.faster + 1
        cat.faster = cat.faster + 1
        r.verdict = "**improvement**"
      end
    end
  end

  print(("# %s · %s CPU time comparison\n"):format(engine, metric))
  print(
    ("**%s** geometric mean time change across **%d** matched cases. Positive values mean slower execution. Both runs use %s inputs.\n"):format(
      percent(math.exp(stats.sum / count)),
      count,
      base.input
    )
  )
  print(
    ("Each case ran in %d fresh processes for the baseline and %d for the new build. The time budget is +%g%% per case.\n"):format(
      base.rounds,
      new.rounds,
      opts.budget
    )
  )
  print(
    ("At the median, **%d** cases exceeded the budget and **%d** improved by more than the same percentage.\n"):format(
      stats.exceeded,
      stats.improved
    )
  )
  if enough then
    local function label(n, word)
      return n .. " " .. word .. (n == 1 and "" or "s")
    end
    print(
      ("The %s 95%% bounds identify **%s** and **%s** outside the budget.\n"):format(
        opts.gate and "simultaneous" or "per-case",
        label(stats.slower, "regression"),
        label(stats.faster, "improvement")
      )
    )
  end
  for _, w in ipairs(warnings) do
    print("> **Warning** " .. w .. "\n")
  end
  if opts.gate then
    print(stats.slower > 0 and "**Gate failed.**\n" or "**Gate passed.**\n")
  end
  if #names > 1 then
    print("## By category\n")
    print("| Category | Cases | Geometric mean time change | Regressions | Improvements |")
    print("|:--|--:|--:|--:|--:|")
    for _, name in ipairs(names) do
      local c = categories[name]
      print(
        ("| %s | %d | %s | %s | %s |"):format(
          name,
          c.count,
          percent(math.exp(c.sum / c.count)),
          enough and c.slower or "—",
          enough and c.faster or "—"
        )
      )
    end
    print()
  end
  local function section(title, direction)
    table.sort(records, function(x, y)
      if x.ratio == y.ratio then
        return x.id < y.id
      end
      return direction * x.ratio > direction * y.ratio
    end)
    local shown = 0
    for _, r in ipairs(records) do
      if
        direction * (r.ratio - 1) > 0
        and (opts.limit == 0 or shown < opts.limit or (opts.gate and r.regression))
      then
        if shown == 0 then
          print("## " .. title .. "\n")
          print(
            "| Case | Baseline µs | New µs | Time change | 95% bounds | Trend before → after | Assessment |"
          )
          print("|:--|--:|--:|--:|:--|:--|:--|")
        end
        local trend = r.old.trend and r.old.trend .. " → " .. r.new.trend or "—"
        print(
          ("| `%s` | %.3f | %.3f | %s | %s | %s | %s |"):format(
            r.id,
            1e6 * r.old[metric],
            1e6 * r.new[metric],
            percent(r.ratio),
            r.interval,
            trend,
            r.verdict
          )
        )
        shown = shown + 1
      end
    end
    if shown > 0 then
      print()
    end
  end
  section("Slower cases", 1)
  section("Faster cases", -1)
  print("## Method\n")
  print(
    "Each ratio divides the new process median by the baseline process median. Trends describe the warm batches. Equal medians are omitted from the tables. The summary includes every matched case.\n"
  )
  print(
    "Bounds combine binomial order statistics for the two medians, assuming independent processes within each run. They cannot capture systematic differences between machines or sessions. Repeat large changes with the same pinned CPU and inspect the batch timelines.\n"
  )
  local schedule = base.calls > 0 and base.calls .. " calls" or a.ms .. " ms target"
  print(("- Schedule with %d batches per process and %s per batch"):format(base.batches, schedule))
  print(("- Suite `%s`"):format(base.suite))
  print(("- Baseline binary `%s`"):format(a.binary or "unrecorded"))
  print(("- New binary `%s`"):format(b.binary or "unrecorded"))
  return opts.gate and stats.slower > 0 and 1 or 0
end

if arg[1] == "--help" then
  print(usage)
  return
end
local ok, status = pcall(function()
  return compare(options())
end)
if not ok then
  io.stderr:write("compare.lua: ", tostring(status), "\n")
  os.exit(2)
end
os.exit(status)
