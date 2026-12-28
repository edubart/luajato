-- Parse the artifact alone, independent of whatever sources are checked out.
-- One observation is a PAIR of processes, never one of the nested batches.
local columns =
  "case\tsplit\tcpu\tpair\torder\tcalls\tfirst_a_us\tfirst_b_us\tbatches_a_us\tbatches_b_us"

local function median(values)
  table.sort(values)
  local n = #values
  if n > 0 then
    return (values[(n + 1) // 2] + values[n // 2 + 1]) / 2
  end
end

-- Largest k satisfying P(Binomial(n, 1/2) < k) <= .05 / (2 * family).
-- n <= 1000 keeps the starting mass representable in binary64.
local function rank(n, family)
  local p, cumulative, k = 2.0 ^ -n, 0, 0
  while cumulative + p <= 0.025 / family do
    cumulative = cumulative + p
    p = p * (n - k) / (k + 1)
    k = k + 1
  end
  return k
end

local function positive(s)
  local n = math.tointeger(s)
  assert(n and n > 0, "expected a positive integer")
  return n
end

local function late(s, n)
  assert(s:match("^%d.*%d$") and not s:find(",,"), "malformed batch times")
  local times = {}
  for value in s:gmatch("%d+") do
    times[#times + 1] = positive(value)
  end
  assert(#times == n, "wrong batch count")
  return median({ times[n - 2], times[n - 1], times[n] })
end

local function parse(path)
  local file <close> = assert(io.open(path, "r"))
  local raw = file:read("a")
  assert(not raw:find("<", 1, true) and raw:sub(-1) == "\n", "malformed paired file")
  local function lines()
    return raw:gmatch("([^\n]*)\n")
  end
  local nextLine = lines()
  local total, n, batches, calls, ms, seed, cpu = nextLine():match(
    "^# paired=1 cases=(%d+) pairs=(%d+) batches=(%d+) calls=(%d+) ms=(%d+) seed=(%d+) cpu=([%d,]+)$"
  )
  assert(total, "invalid paired header")
  local p = {
    raw = raw,
    rows = {},
    pairs = positive(n),
    batches = positive(batches),
    calls = math.tointeger(calls),
    ms = math.tointeger(ms),
    seed = positive(seed),
    cpu = cpu,
  }
  total = positive(total)
  assert(
    total <= 1000
      and p.pairs <= 1000
      and p.batches >= 3
      and p.batches <= 10000
      and p.ms
      and p.calls
      and ((p.calls > 0 and p.ms == 0) or (p.ms > 0 and p.calls == 0)),
    "bad paired schedule"
  )
  local cpus = {}
  for id in cpu:gmatch("%d+") do
    assert(not cpus[id] and tostring(tonumber(id)) == id, "repeated or invalid CPU")
    cpus[id] = true
  end
  assert(cpu:match("^%d") and cpu:match("%d$") and not cpu:find(",,"), "invalid CPU list")
  for _, key in ipairs({ "a", "b", "suite", "driver" }) do
    local value = (nextLine() or ""):match("^# " .. key .. " (%x+)$")
    assert(value and #value == 64, "missing or invalid " .. key .. " fingerprint")
    p[key] = value
  end
  p.host = assert((nextLine() or ""):match("^# host ([^%c]+)$"), "missing host")
  p.utc = assert(
    (nextLine() or ""):match("^# utc (%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ)$"),
    "missing date"
  )
  local pilots, rows, completed = {}, {}, false
  if p.calls == 0 then
    for i = 1, total do
      local id, size, warmup, data = (nextLine() or ""):match(
        "^# pilot (%S+) (%d+) %d+ (%d+) ([%d,]+)$"
      )
      assert(id and not pilots[id], "missing or duplicate pilot")
      warmup = positive(warmup)
      assert(warmup & (warmup + 1) == 0, "invalid pilot calibration")
      late(data, 3)
      pilots[id] = positive(size)
    end
  end
  assert(nextLine() == columns, "bad paired columns")
  for line in nextLine do
    assert(not completed, "data after completion")
    if line:sub(1, 1) == "#" then
      completed = line == "# completed=" .. (total * p.pairs)
      assert(completed, "invalid paired totals")
    else
      local id, split, core, round, order, size, a, b = line:match(
        "^([%w_]+/[%w_]+/[%w_%-]+)\t(%w+)\t(%d+)\t(%d+)\t(%u%u)\t(%d+)\t%d+\t%d+\t([%d,]+)\t([%d,]+)$"
      )
      assert(
        id
          and (split == "train" or split == "holdout" or split == "evaluation")
          and cpus[core]
          and (order == "AB" or order == "BA"),
        "invalid paired record"
      )
      round, size = positive(round), positive(size)
      assert(size == (pilots[id] or p.calls), "inconsistent call count for " .. id)
      local r = rows[id]
      if not r then
        r =
          { id = id, split = split, cpu = core, calls = size, wins = 0, pairs = 0, ratios = {}, AB = {}, BA = {} }
        rows[id] = r
        p.rows[#p.rows + 1] = r
      end
      assert(
        r.split == split and r.cpu == core and round == r.pairs + 1 and round <= p.pairs,
        "inconsistent, missing or duplicate pair for " .. id
      )
      r.pairs = round
      local ratio = late(a, p.batches) / late(b, p.batches)
      r.ratios[round] = ratio
      table.insert(r[order], ratio)
      if ratio > 1 then
        r.wins = r.wins + 1
      end
    end
  end
  assert(completed and #p.rows == total, "incomplete paired run")
  for _, r in ipairs(p.rows) do
    assert(r.pairs == p.pairs, "missing pairs for " .. r.id)
  end
  table.sort(p.rows, function(x, y)
    return x.id < y.id
  end)
  return p
end

-- 'family' is the number of cases that share the 5% error, all of them by default.
return function(path, budget, family)
  budget = budget or 5
  assert(budget >= 0 and budget < 100, "budget must be a percentage in [0, 100)")
  local p = parse(path)
  p.budget = budget
  p.counts = { improvement = 0, regression = 0, within = 0, uncertain = 0 }
  local k = rank(p.pairs, family or #p.rows)
  p.rank = k
  p.minimum = math.ceil(math.log(40 * #p.rows, 2))
  local lower, upper = 1 / (1 + budget / 100), 1 / (1 - budget / 100)
  local sum = 0
  for _, row in ipairs(p.rows) do
    row.speedup = median(row.ratios)
    row.ab, row.ba = median(row.AB), median(row.BA)
    row.abCount = #row.AB
    row.status = "uncertain"
    if k > 0 then
      row.low, row.high = row.ratios[k], row.ratios[p.pairs + 1 - k]
      if row.high < lower then
        row.status = "regression"
      elseif row.low > upper then
        row.status = "improvement"
      elseif row.low >= lower and row.high <= upper then
        row.status = "within"
      end
    end
    p.counts[row.status] = p.counts[row.status] + 1
    sum = sum + math.log(row.speedup)
    row.ratios, row.AB, row.BA = nil, nil, nil
  end
  p.geomean = math.exp(sum / #p.rows)
  return p
end
