return function(x)
  local load = dofile(x.dir .. "../paired/stats.lua")
  local aa, p = load(x.path .. "aa.tsv"), load(x.path .. "paired.tsv")
  local base = x.executable("qlua")
  assert(
    aa.suite == x.run.suite
      and p.suite == aa.suite
      and aa.a == base
      and aa.b == base
      and p.a == base
      and p.b == x.executable("pgo"),
    "paired experiment suite or executable mismatch"
  )
  for _, key in ipairs({ "driver", "host", "cpu", "seed", "batches", "pairs", "ms", "calls" }) do
    assert(aa[key] == p[key], "different paired " .. key)
  end
  assert(p.rank > 0, "too few pairs for simultaneous intervals")
  local counts, rows = {}, {}
  local function summary(test, name)
    local c = test.counts
    table.insert(
      counts,
      {
        name,
        #test.rows,
        ("%.4f×"):format(test.geomean),
        c.improvement,
        c.within,
        c.regression,
        c.uncertain,
      }
    )
  end
  summary(aa, "A/A · identical QLua")
  summary(p, "A/B · PGO vs regular")
  local n, risk = 0, 0
  for _, id in ipairs(x.run.ids) do
    if x.run.rows[id].split == "evaluation" then
      n = n + 1
    end
  end
  assert(n == #p.rows and n == #aa.rows, "paired tests require complete evaluation set")
  local byId = {}
  for i, r in ipairs(p.rows) do
    local a = aa.rows[i]
    assert(
      a.id == r.id
        and r.cpu == a.cpu
        and a.split == "evaluation"
        and r.split == "evaluation"
        and x.run.rows[r.id].split == r.split,
      "paired evaluation mismatch"
    )
    byId[r.id] = a
  end
  table.sort(p.rows, function(a, b)
    if a.low == b.low then
      return a.id < b.id
    end
    return a.low > b.low
  end)
  for _, r in ipairs(p.rows) do
    if r.status == "uncertain" and r.low < 1 / 1.05 then
      risk = risk + 1
    end
    local a = byId[r.id]
    local label = ({
      within = "Within 5%",
      regression = "Slower",
      improvement = "Faster",
      uncertain = "Unresolved",
    })[r.status]
    table.insert(
      rows,
      {
        x.inspect(r.id),
        label,
        x.tag(r.speedup),
        ("%.3f–%.3f"):format(r.low, r.high),
        r.wins .. "/" .. r.pairs,
        x.ratio(r.ab),
        x.ratio(r.ba),
        ("%.3f×"):format(a.speedup),
        r.calls,
      }
    )
  end
  local c = p.counts
  local lead = ([[<h3>Can we distinguish the PGO effect from noise?</h3>
 <p>On %d evaluation workloads, the geometric mean of paired speedups is <b>%.3f×</b>. At a 5%% CPU time budget, %d improvements and %d regressions cleared the simultaneous bounds. The identical-binary control flagged %d changes.</p>]]):format(
    n,
    p.geomean,
    c.improvement,
    c.regression,
    aa.counts.improvement + aa.counts.regression
  )
  local detail = ([[<p class="note">For each case, a separate A pilot sets one call count for both builds. Each of %d pairs uses two fresh processes, in randomized order on the same CPU. Divide A by B using the median of each process’s last three batches. The median of these paired ratios is the estimate. A/A repeats the design with both paths pointing at regular QLua. A/B uses regular QLua then PGO as labels A and B.</p>
 <h3>Evaluation cases ordered by lower bound</h3>
 <p class="note">AB and BA show the two run orders separately. The interval spans ranks %d to %d of the sorted ratios. The binomial sign method with Bonferroni correction targets at least 95%% simultaneous coverage within each experiment, assuming independent pairs with a common median. An unresolved case can include a meaningful regression. A/A and A/B calibrate independently.</p>]]):format(
    p.pairs,
    p.rank,
    p.pairs - p.rank + 1
  )
  return "PGO transfer",
    ("%.3f×"):format(p.geomean),
    ("%d paired evaluations · %d unresolved"):format(n, c.uncertain),
    lead .. x.table(
      { "Comparison", "Cases", "Gain", "Faster", "Within 5%", "Slower", "Unresolved" },
      counts
    ) .. ("<p>Of %d unresolved comparisons, %d still allow a slowdown greater than 5%%. Sort by the lower bound to inspect the largest risks.</p>"):format(
      c.uncertain,
      risk
    ) .. detail .. x.table(
      { "Case", "Result", "PGO gain", "95% bounds", "Wins", "AB", "BA", "A/A", "Calls / batch" },
      rows,
      true
    ) .. '<div class="files">' .. x.attach("aa", aa.raw, "A/A") .. x.attach(
      "paired",
      p.raw,
      "A/B"
    ) .. "</div>"
end
