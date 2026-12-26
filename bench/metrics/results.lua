-- Read the raw counters exactly once. Every reported ratio is computed within
-- one process, then reduced across fresh processes. Missing is never zero.
local dir = (debug.getinfo(1, "S").source:match("^@(.*/)") or "")
local E = dofile(dir .. "events.lua")
-- The same TSV event fields feed the perf and Hyperfine reports. Get the
-- order from the writer so removing an event cannot shift another metric.
local counters = {}
for name in assert(E.columns:match("peak_kib\t(.-)\trunning_pct")):gmatch("[^\t]+") do
  counters[#counters + 1] = name
end
assert(#counters == #E.names, "inconsistent counter schema")
local M = { keys = { "cpu_us", "peak_kib" } }
for _, group in ipairs({ counters, { "ipc", "cache_pct", "cache_mpki", "branch_mpki" } }) do
  for _, key in ipairs(group) do
    table.insert(M.keys, key)
  end
end

local function number(s, optional)
  if optional and s == "-" then
    return nil
  end
  return assert(s and s:match("^%d+$") and math.tointeger(s), "invalid metrics value")
end
local valid = { qlua = true, tier1 = true, off = true, stock = true, luajit = true, pgo = true }
local function list(s)
  local a, seen = {}, {}
  for word in s:gmatch("[^,]+") do
    assert(not seen[word], "duplicate list entry")
    seen[word] = true
    table.insert(a, word)
  end
  assert(#a > 0 and table.concat(a, ",") == s, "invalid list")
  return a, seen
end
local function median(t)
  table.sort(t)
  return (t[(#t + 1) // 2] + t[#t // 2 + 1]) / 2
end
local function divide(x, y, k)
  if x and y and y > 0 then
    return x / y * (k or 1)
  end
end
function M.load(path, run, digest, full)
  local file <close> = assert(io.open(path))
  local raw = file:read("a")
  assert(
    not raw:find("<", 1, true) and raw:sub(-1) == "\n" and not raw:find("\n\n", 1, true),
    "invalid metrics text"
  )
  local line = raw:gmatch("([^\n]+)\n")
  local host = assert(line():match("^# %S+ (.+)$"))
  assert(host:match("%S"), "invalid metrics host")
  local backend, rounds, total, engines, cpus, fixed = line():match(
    "^# metrics=1 backend=(%w+) rounds=(%d+) cases=(%d+) engines=(%S+) cpus=([%d,]+) calls=(%d+)$"
  )
  assert(
    (backend == "perf" or backend == "cpu" or backend == "hyperfine")
      and tonumber(rounds) > 0
      and tonumber(total) > 0,
    "invalid metrics header"
  )
  rounds, total, fixed = tonumber(rounds), tonumber(total), tonumber(fixed)
  local names, active = list(engines)
  local _, processors = list(cpus)
  local version = backend == "perf" and assert(line():match("^# perf version (.+)$")) or nil
  local hf = backend == "hyperfine"
  local keys = { table.unpack(M.keys) }
  if hf then
    version = assert(line():match("^# hyperfine (.+)$"))
    keys[#keys + 1] = "process_cpu_us"
    keys[#keys + 1] = "process_peak_kib"
  end
  local configuration = line()
  local profile, seed, threshold = configuration:match("^# input=(%w+) data=(%d+) threshold=(%w+)$")
  assert(
    profile and seed and (threshold == "default" or threshold:match("^%d+$")),
    "invalid metrics configuration"
  )
  local schedule = line():match("^# schedule (%w+)$")
  assert(
    schedule == "automatic"
      or schedule and #schedule == 64 and schedule:match("^%x+$") and fixed == 0,
    "invalid metrics schedule"
  )
  local function hash(key)
    local h = (line() or ""):match("^# " .. key .. " (%x+)$")
    assert(h and #h == 64, "invalid metrics digest for " .. key)
    return h
  end
  local baseline, suite, driver = hash("baseline"), hash("suite"), hash("driver")
  if run then
    assert(digest == baseline and run.suite == suite, "metrics do not belong to this timing run")
    assert(
      profile == run.input
        and tonumber(seed) == run.data
        and threshold == (run.raw:match("\n# threshold (%d+)\n") or "default"),
      "different metrics configuration"
    )
    if full then
      assert(total == #run.ids, "incomplete metrics selection")
      for e in pairs(run.engines) do
        assert(active[e], "missing metrics engine " .. e)
      end
    end
  end
  local binary = {}
  for _, e in ipairs(names) do
    assert(valid[e], "unknown metrics engine")
    binary[e] = hash(e)
    if run then
      assert(
        run.engines[e] and binary[e] == run.raw:match("\n# " .. e .. " [^\n]+ (%x+)\n"),
        "different metrics executable for " .. e
      )
    end
  end
  local header = E.columns .. (hf and "\tprocess_cpu_us\tprocess_peak_kib" or "")
  assert(line() == header, "bad metrics columns")
  local fields = {}
  for name in header:gmatch("[^\t]+") do
    fields[#fields + 1] = name
  end
  local rows, ids, done, count, low, short, complete = {}, {}, false, 0, 0, 0, 0
  for s in line do
    assert(not done, "unexpected data after metrics totals")
    if s:sub(1, 1) == "#" then
      assert(tonumber(s:match("^# passed=(%d+) failed=0$")) == count, "invalid metrics totals")
      done = true
    else
      local t, width = {}, 0
      for v in (s .. "\t"):gmatch("([^\t]*)\t") do
        width = width + 1
        assert(fields[width] and v ~= "", "bad metrics row")
        t[fields[width]] = v
      end
      assert(width == #fields, "bad metrics row")
      local id, e, r, cpu, n = t.case, t.engine, number(t.round), t.cpu, number(t.calls)
      assert(
        id:match("^[%w_]+/[%w_]+/[%w_%-]+$")
          and active[e]
          and processors[cpu]
          and r >= 1
          and r <= rounds,
        "bad metrics row"
      )
      local us, rss = number(t.cpu_us), number(t.peak_kib, true)
      assert(
        us > 0 and (not rss or rss > 0) and n > 0 and (fixed == 0 or n == fixed),
        "invalid duration, RSS or call count"
      )
      if run then
        local b = run.rows[id] and run.rows[id].data
        assert(b and b[e], "unsupported metrics case or engine")
        local expected = b.qlua.schedule.n
        if b.stock and run.calls == 0 then
          expected = math.min(expected, math.ceil(0.060 / b.stock.warm))
        end
        assert(
          schedule ~= "automatic" or n == (fixed > 0 and fixed or expected),
          "wrong metrics schedule"
        )
      end
      if not rows[id] then
        rows[id] = { calls = n, cpu = cpu, engines = {} }
        ids[#ids + 1] = id
      end
      local row = rows[id]
      assert(row.calls == n and row.cpu == cpu, "inconsistent metrics schedule")
      local data = row.engines[e] or { samples = {}, stats = {} }
      row.engines[e] = data
      assert(r == #data.samples + 1, "out-of-order or duplicate metrics round")
      local running = tonumber(t.running_pct)
      local have = 0
      for _, k in ipairs(counters) do
        t[k] = number(t[k], true)
        if t[k] then
          have = have + 1
        end
      end
      if have > 0 then
        if hf then
          assert(
            t.running_pct == "-"
              and t.pmu == "hyperfine"
              and (t.cycles or t.instructions)
              and t.cycles ~= 0
              and t.instructions ~= 0,
            "invalid Hyperfine counters"
          )
        else
          assert(
            backend == "perf"
              and running
              and running > 0
              and running <= 100
              and t.pmu:match("^[%w_]+$")
              and t.pmu ~= "hyperfine",
            "invalid performance counter scope"
          )
        end
        assert(not row.pmu or row.pmu == t.pmu, "different PMUs for one workload")
        row.pmu = t.pmu
      else
        assert(t.running_pct == "-" and t.pmu == "-", "invalid missing counters")
      end
      local sample = { cpu_us = us / n, peak_kib = rss }
      if hf then
        sample.process_cpu_us = number(t.process_cpu_us)
        sample.process_peak_kib = number(t.process_peak_kib)
        assert(
          sample.process_cpu_us > 0 and sample.process_peak_kib > 0,
          "invalid Hyperfine process totals"
        )
      end
      if us < 1000 then
        short = short + 1
      end
      if hf or running and running >= 95 then
        if have == #counters then
          complete = complete + 1
        end
        for _, k in ipairs(counters) do
          if t[k] then
            sample[k] = hf and t[k] or t[k] / n
          end
        end
        sample.ipc = divide(t.instructions, t.cycles)
        sample.cache_pct = divide(t.cache_misses, t.cache_refs, 100)
        sample.cache_mpki = divide(t.cache_misses, t.instructions, 1000)
        sample.branch_mpki = divide(t.branch_misses, t.instructions, 1000)
      elseif running then
        low = low + 1
      end
      data.samples[r] = sample
      count = count + 1
    end
  end
  assert(done and #ids == total, "incomplete metrics data")
  table.sort(ids)
  for _, id in ipairs(ids) do
    for _, e in ipairs(names) do
      local d = rows[id].engines[e]
      if d then
        assert(#d.samples == rounds, "missing metrics rounds")
        for _, k in ipairs(keys) do
          local values = {}
          for _, sample in ipairs(d.samples) do
            values[#values + 1] = sample[k]
          end
          if #values == rounds then
            d.stats[k] = median(values)
          end
        end
      else
        assert(
          e == "luajit" and (not run or not run.rows[id].data.luajit),
          "missing metrics engine " .. e .. " for " .. id
        )
      end
    end
  end
  return {
    raw = raw,
    keys = keys,
    ids = ids,
    rows = rows,
    engines = names,
    rounds = rounds,
    backend = backend,
    host = host,
    cpu = cpus,
    binary = binary,
    suite = suite,
    baseline = baseline,
    driver = driver,
    version = version,
    count = count,
    low = low,
    short = short,
    complete = complete,
    configuration = configuration,
    schedule = schedule,
  }
end
return M
