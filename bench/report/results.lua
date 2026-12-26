-- One row per fresh process. First aggregate batches WITHIN that process.
-- Never count multiple batches from a single VM as independent replicates.
local function median(t)
  local a = { table.unpack(t) }
  table.sort(a)
  local n = #a
  return (a[(n + 1) // 2] + a[n // 2 + 1]) / 2
end
local function summarize(a)
  local m = median(a)
  local deviations = {}
  for i, x in ipairs(a) do
    deviations[i] = math.abs(x - m) / m
  end
  return m, median(deviations)
end
local function classify(a)
  -- Require a majority of fresh processes to move in the same direction.
  local slower, faster, spread = 0, 0, 0
  for i, early in ipairs(a.early) do
    local diff = a.warm[i] / early
    if diff > 1.10 then
      slower = slower + 1
    elseif diff < 0.90 then
      faster = faster + 1
    end
    local t = a.series[i]
    local n = #t
    local last = { t[n - 2], t[n - 1], t[n] }
    if math.max(table.unpack(last)) / math.min(table.unpack(last)) > 1.15 then
      spread = spread + 1
    end
  end
  local cutoff = #a.warm / 2
  if slower > cutoff then
    return "degrading"
  end
  if faster > cutoff then
    return "warming"
  end
  if spread > cutoff then
    return "variable"
  end
  return "level"
end
local legacy = "case\tsplit\tcompat\tcpu\tengine\tround\tfirst_s\titerations\tbatch_s"
local current =
  "case\tsplit\tcompat\tcpu\tengine\tround\tfirst_us\twarmup_calls\titerations\tbatches_us"
local supported = { qlua = true, stock = true, luajit = true, pgo = true, off = true, tier1 = true }
return function(input, requiredEngine)
  local file <close> = assert(io.open(input))
  local raw = file:read("a")
  assert(not raw:find("<", 1, true), "invalid metadata")
  local rows, ids, headers, engines = {}, {}, {}, {}
  local rounds, total, passed, failed, skipped, columns
  local batches, calls, profile, seed, suite
  for line in raw:gmatch("[^\n]+") do
    assert(not passed, "unexpected data after totals")
    if line:match("^# passed=") then
      passed, failed, skipped = line:match("^# passed=(%d+) failed=(%d+) skipped=(%d+)$")
      assert(passed, "bad totals")
    elseif line:match("^# ") then
      assert(not columns, "misplaced header")
      headers[#headers + 1] = line:sub(3)
      if line:match("^# rounds=") then
        rounds = tonumber(line:match("rounds=(%d+)"))
        total = tonumber(line:match("cases=(%d+)"))
        for name in line:match("engines=(%S+)"):gmatch("[^,]+") do
          assert(supported[name] and not engines[name], "invalid engine " .. name)
          engines[name] = true
        end
      elseif line:match("^# suite ") then
        suite = line:match("^# suite (%x+)$")
      elseif line:match("^# protocol=") then
        batches, calls, profile, seed =
          line:match("^# protocol=2 batches=(%d+) calls=(%d+) input=(%w+) data=(%d+)$")
        batches, calls, seed = tonumber(batches), tonumber(calls), tonumber(seed)
        assert(batches and batches >= 3 and seed > 0 and seed <= 2147483646, "bad protocol")
      end
    elseif line == current or line == legacy then
      assert(not columns and rounds and rounds > 0 and total and total > 0, "bad header")
      assert((line == current) == (batches ~= nil), "inconsistent protocol")
      columns = line
    else
      local id, split, compat, cpu, e, r, values =
        line:match("^(%S+)\t(%S+)\t(%S+)\t(%S+)\t(%w+)\t(%d+)\t(.+)$")
      assert(
        columns
          and id
          and id:match("^[%w_]+/[%w_]+/[%w_%-]+$")
          and (split == "train" or split == "holdout" or split == "evaluation")
          and (compat == "all" or compat == "55")
          and (cpu == "-" or cpu:match("^%d+$"))
          and engines[e],
        "bad sample: " .. line
      )
      if not rows[id] then
        ids[#ids + 1] = id
        rows[id] = { split = split, compat = compat, cpu = cpu, data = {} }
      end
      local row = rows[id]
      assert(
        row.split == split and row.compat == compat and row.cpu == cpu,
        "inconsistent row " .. id
      )
      row.data[e] = row.data[e] or { first = {}, warm = {}, early = {}, series = {}, count = 0 }
      local a = row.data[e]
      r = tonumber(r)
      assert(r >= 1 and r <= rounds and not a.warm[r], "bad round " .. id)
      a.count = a.count + 1
      if columns == current then
        local first, w, n, t = values:match("^(%d+)\t(%d+)\t(%d+)\t([%d,]+)$")
        w, n = tonumber(w), tonumber(n)
        assert(
          n and n > 0 and (calls == 0 and w > 0 and w & (w + 1) == 0 or calls == n and w == 0),
          "bad schedule " .. id
        )
        local series = {}
        for x in t:gmatch("%d+") do
          assert(tonumber(x) > 0, "invalid batch " .. id)
          series[#series + 1] = tonumber(x) / (n * 1e6)
        end
        assert(
          #series == batches and not t:find(",,") and t:match("^%d.*%d$"),
          "bad batch count " .. id
        )
        if r == 1 then
          a.schedule = { warmup = w, n = n }
        end
        -- Keep integral microseconds until after the median. Different pairs
        -- with the same sum must tie, even on half-microsecond boundaries.
        a.first[r] = tonumber(first)
        a.early[r] = series[1]
        a.series[r] = series
        a.warm[r] = median({ series[batches - 2], series[batches - 1], series[batches] })
      else
        local first, n, t = values:match("^([%d.]+)\t(%d+)\t([%d.]+)$")
        assert(
          first and tonumber(first) and tonumber(n) > 0 and tonumber(t) > 0,
          "bad sample " .. id
        )
        a.first[r], a.warm[r] = tonumber(first), tonumber(t) / tonumber(n)
        a.early[r] = a.warm[r]
      end
    end
  end
  assert(failed == "0" and #ids == total, "incomplete run or failures")
  requiredEngine = requiredEngine or "qlua"
  assert(engines[requiredEngine], "report requires " .. requiredEngine)
  local tests, omitted = 0, 0
  table.sort(ids)
  for _, id in ipairs(ids) do
    local row = rows[id]
    for e in pairs(engines) do
      local a = row.data[e]
      if e == "luajit" and row.compat == "55" then
        assert(not a)
        omitted = omitted + 1
      else
        assert(a and a.count == rounds, "missing samples for " .. id .. " " .. e)
        tests = tests + 1
        if batches then
          a.trend = classify(a)
        end
        a.firstSamples = a.first
        a.first = median(a.first)
        if columns == current then
          a.first = a.first / 1e6
          for i, us in ipairs(a.firstSamples) do
            a.firstSamples[i] = us / 1e6
          end
        end
        a.early = median(a.early)
        a.samples = a.warm
        a.warm, a.mad = summarize(a.samples)
        a.drift = a.warm / a.early
      end
    end
  end
  assert(tests == tonumber(passed) and omitted == tonumber(skipped), "inconsistent totals")
  return {
    raw = raw,
    headers = headers,
    rounds = rounds,
    tests = tests,
    rows = rows,
    ids = ids,
    engines = engines,
    batches = batches or 1,
    calls = calls or 0,
    input = profile or "fixed",
    data = seed or 1729,
    suite = suite,
  }
end
