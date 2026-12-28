-- Compare matched budgets across builds. A positive change always means
-- the numerical value rose (desirable for IPC, often undesirable for costs).
local dir = arg[0]:match("^(.*/)") or ""
local results = dofile(dir .. "results.lua")
assert(
  #arg >= 2 and #arg <= 4 and (not arg[4] or arg[4] == "--tsv"),
  "usage: lua5.5 metrics/compare.lua BEFORE.tsv AFTER.tsv [engine [--tsv]]"
)
local e = arg[3] or "luajato"
local a, b = results.load(arg[1]), results.load(arg[2])
for _, k in ipairs({
  "host",
  "backend",
  "configuration",
  "driver",
  "suite",
  "version",
  "cpu",
  "rounds",
}) do
  assert(a[k] == b[k], "different metrics " .. k)
end
assert(a.binary[e] and b.binary[e], "missing engine " .. e)
assert(table.concat(a.engines, ",") == table.concat(b.engines, ","), "different engine schedule")
assert(table.concat(a.ids, "\n") == table.concat(b.ids, "\n"), "different workloads")
local keys = a.keys
local function delta(x, y)
  if x and y and x > 0 and y > 0 then
    return math.log(y / x)
  end
end
local function change(d)
  return d and ("%.5f"):format((math.exp(d) - 1) * 100) or "-"
end
local sums, counts, rows = {}, {}, {}
for _, id in ipairs(a.ids) do
  local left, right = a.rows[id], b.rows[id]
  assert(
    left.calls == right.calls and left.cpu == right.cpu and left.pmu == right.pmu,
    "different calls, CPU or PMU for " .. id
  )
  local x, y = left.engines[e], right.engines[e]
  assert((x == nil) == (y == nil), "different availability for " .. id)
  if x then
    local row = { id }
    for i, k in ipairs(keys) do
      local old, new = x.stats[k], y.stats[k]
      local d = delta(old, new)
      sums[i] = (sums[i] or 0) + (d or 0)
      counts[i] = (counts[i] or 0) + (d and 1 or 0)
      row[#row + 1] = old or "-"
      row[#row + 1] = new or "-"
      row[#row + 1] = change(d)
    end
    rows[#rows + 1] = table.concat(row, "\t")
  end
end
assert(#rows > 0, "no shared measurements")
if arg[4] then
  local header = { "case" }
  for _, k in ipairs(keys) do
    for _, suffix in ipairs({ "_before", "_after", "_change_pct" }) do
      header[#header + 1] = k .. suffix
    end
  end
  print(table.concat(header, "\t"))
  print(table.concat(rows, "\n"))
else
  print(("# %s · %d workloads · %d rounds per build"):format(e, #rows, a.rounds))
  print(("\n%s → %s\n"):format(a.binary[e]:sub(1, 12), b.binary[e]:sub(1, 12)))
  print(
    "Geometric mean change across positive matched medians. Positive means higher. These are descriptive comparisons across runs.\n"
  )
  print("| Metric | Pairs | Change |\n|:--|--:|--:|")
  for i, k in ipairs(keys) do
    local n = counts[i]
    print(
      ("| %s | %d | %s |"):format(
        k,
        n,
        n > 0 and ("%+.2f%%"):format((math.exp(sums[i] / n) - 1) * 100) or "—"
      )
    )
  end
end
