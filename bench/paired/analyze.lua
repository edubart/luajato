local usage = [[
lua5.5 paired/analyze.lua FILE [--format markdown|tsv] [--budget PCT] [--gate]
  A is the reference. A/B above 1 means B is faster.
  --budget PCT   practical change in CPU time, default 5 percent
  --gate         exit 1 for a supported regression, 2 for insufficient pairs
  --format tsv   emit the case-level estimates and simultaneous intervals
]]
if arg[1] == "--help" then
  print(usage)
  return
end
local loadStudy = dofile((arg[0]:match("^(.*)/") or ".") .. "/stats.lua")

local function tsv(p)
  print("case", "split", "pairs", "calls", "speedup", "low", "high", "wins", "status")
  for _, r in ipairs(p.rows) do
    print(r.id, r.split, r.pairs, r.calls, r.speedup, r.low or "-", r.high or "-", r.wins, r.status)
  end
end
local function fmt(x)
  return x and ("%.4f×"):format(x) or "—"
end
local function markdown(p)
  local counts = p.counts
  local title = p.a == p.b and "A/A control" or "A/B comparison"
  print(("# %s on %d cases\n"):format(title, #p.rows))
  print(
    ("**%.4f×** geometric mean of median paired speedups. A is the reference. Higher than 1× favors B.\n"):format(
      p.geomean
    )
  )
  print(
    ("With a ±%g%% budget on B’s CPU time, %d cases improved, %d regressed, %d stayed within budget and %d remain uncertain.\n"):format(
      p.budget,
      counts.improvement,
      counts.regression,
      counts.within,
      counts.uncertain
    )
  )
  print(
    ("%d fresh pairs per case, %d batches per process, CPUs `%s`. %s\n"):format(
      p.pairs,
      p.batches,
      p.cpu,
      p.calls > 0 and ("Each batch used %d calls."):format(p.calls)
        or ("A separate baseline pilot targeted %d ms to set one shared batch size per case."):format(
          p.ms
        )
    )
  )
  if p.rank == 0 then
    print(
      ("**Insufficient pairs.** At least %d are needed for simultaneous intervals across these cases.\n"):format(
        p.minimum
      )
    )
  else
    print(
      ("The simultaneous 95%% intervals use ranks %d and %d across %d pairs, with a Bonferroni correction over all %d cases. They assume independent pairs and a stable median. The overall geometric mean is descriptive.\n"):format(
        p.rank,
        p.pairs + 1 - p.rank,
        p.pairs,
        #p.rows
      )
    )
  end
  print(
    "Each pair divides A’s median time for the last three batches by B’s. Wins count strict leads for B. The AB and BA columns show medians by execution order to help identify order effects.\n"
  )
  table.sort(p.rows, function(a, b)
    if a.speedup == b.speedup then
      return a.id < b.id
    end
    return a.speedup < b.speedup
  end)
  print("| Case | Split | CPU | Calls/batch | B wins | A/B | Low | High | AB | BA | Decision |")
  print("|:--|:--|--:|--:|--:|--:|--:|--:|--:|--:|:--|")
  for _, r in ipairs(p.rows) do
    print(
      ("| `%s` | %s | %s | %d | %d/%d | %s | %s | %s | %s | %s | %s |"):format(
        r.id,
        r.split,
        r.cpu,
        r.calls,
        r.wins,
        p.pairs,
        fmt(r.speedup),
        fmt(r.low),
        fmt(r.high),
        fmt(r.ab),
        fmt(r.ba),
        r.status
      )
    )
  end
  print("\n## Provenance\n")
  print(p.utc .. " · " .. p.host .. " · seed " .. p.seed .. "\n")
  print("- A `" .. p.a .. "`")
  print("- B `" .. p.b .. "`")
  print("- Workloads `" .. p.suite .. "`")
  print("- Driver `" .. p.driver .. "`")
end
local function main()
  local path = assert(arg[1], usage)
  local budget, format, gate = 5, "markdown", false
  local i = 2
  while i <= #arg do
    local key = arg[i]
    if key == "--gate" then
      gate = true
    elseif key == "--budget" then
      i = i + 1
      budget = assert(tonumber(arg[i]), "numeric budget required")
    elseif key == "--format" then
      i = i + 1
      format = arg[i]
      assert(format == "markdown" or format == "tsv", usage)
    else
      error(usage)
    end
    i = i + 1
  end
  local p = loadStudy(path, budget)
  if format == "tsv" then
    tsv(p)
  else
    markdown(p)
  end
  if gate then
    assert(p.rank > 0, "gate needs at least " .. p.minimum .. " pairs")
    if p.counts.regression > 0 then
      return 1
    end
  end
  return 0
end
local ok, code = pcall(main)
if not ok then
  io.stderr:write(code, "\n")
  os.exit(2)
end
os.exit(code)
