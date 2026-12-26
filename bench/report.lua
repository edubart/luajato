-- lua5.5 report.lua results/baseline.tsv [--metrics FILE] [--diagnostics FILE] [--thresholds FILE] > REPORT.html
local input = assert(arg[1], "provide a TSV file")
local templateDir = (arg[0]:match("^(.*)/") or ".") .. "/report/"
local loadResults = dofile(templateDir .. "results.lua")
local run = loadResults(input)
local trace, series, study, extraHeaders, sweep, research, metrics =
  dofile(templateDir .. "attachments.lua")(run, input, loadResults, templateDir)
local ids, rows, headers, engines = run.ids, run.rows, run.headers, run.engines
local function geomean(a)
  if #a == 0 then
    return nil
  end
  local s = 0
  for _, x in ipairs(a) do
    s = s + math.log(x)
  end
  return math.exp(s / #a)
end
local function ratio(x)
  return x and (x < 0.01 and ("%.4f×"):format(x) or ("%.2f×"):format(x)) or "—"
end
local function keys(t)
  local a = {}
  for k in pairs(t) do
    a[#a + 1] = k
  end
  table.sort(a)
  return a
end
local function add(groups, key, id)
  groups[key] = groups[key] or {}
  table.insert(groups[key], id)
end
local cats, areas, sets, libs = {}, {}, {}, {}
for _, id in ipairs(ids) do
  local row = rows[id]
  add(cats, id:match("^[^/]+"), id)
  add(areas, id:match("^[^/]+/[^/]+"), id)
  add(sets, row.split, id)
  if row.split ~= "train" then
    add(sets, "reserved", id)
  end
  if row.data.qlua.trend then
    add(sets, row.data.qlua.trend, id)
  end
  add(sets, row.compat == "55" and "Lua 5.5 only" or "Portable", id)
  if id:match("^libraries/bint/") then
    add(libs, "lua-bint", id)
  end
  if id:match("/dkjson_") then
    add(libs, "dkjson", id)
  end
  if id:match("/argparse_") then
    add(libs, "argparse", id)
  end
end
local function ratios(group, e, metric)
  local a, wins = {}, 0
  for _, id in ipairs(group) do
    local data = rows[id].data
    if data[e] then
      local x, y = data[e][metric], data.qlua[metric]
      if e == "pgo" then
        x, y = y, x
      end
      if x > 0 and y > 0 then
        a[#a + 1] = x / y
        if x > y then
          wins = wins + 1
        end
      end
    end
  end
  return a, wins
end
local function read(path)
  local f <close> = assert(io.open(path))
  return f:read("a")
end
local function escape(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end
local function stat(group, e, metric)
  local a, w = ratios(group, e, metric or "warm")
  return geomean(a), w, #a
end
local names =
  { stock = "Lua 5.5", luajit = "LuaJIT", pgo = "PGO", off = "Interpreter", tier1 = "Tier 1" }
local comparisons = {}
for _, e in ipairs({ "stock", "luajit", "tier1", "off", "pgo" }) do
  if engines[e] then
    comparisons[#comparisons + 1] = e
  end
end
local function block(t)
  return table.concat(t, "\n")
end
local function tag(x)
  return ('<strong class="%s">%s</strong>'):format(
    not x and "muted" or x > 1.02 and "up" or x < 0.98 and "down" or "neutral",
    ratio(x)
  )
end
local labels = {
  lua55 = "Lua 5.5 features",
  stdlib = "Standard library",
  classic = "Classic suites",
  loops = "Hot loops",
  runtime = "Runtime",
  algorithms = "Algorithms",
  applications = "Applications",
  languages = "Languages",
  libraries = "Libraries",
  numeric = "Numerics",
  graphics = "Graphics",
}
local function headline(e)
  local group = e == "pgo" and (sets.evaluation or sets.holdout) or ids
  local x, w, n = stat(group or ids, e)
  local title = e == "pgo"
      and ("PGO vs QLua" .. (sets.evaluation and " · evaluation" or sets.holdout and " · holdout" or ""))
    or "QLua vs " .. names[e]
  return ('<article class="score %s"><h3>%s</h3><b>%s</b><div class="meter"><i style="width:%.2f%%"></i></div><p>%s</p></article>'):format(
    e,
    title,
    ratio(x),
    100 * w / math.max(n, 1),
    n == 0 and "No eligible comparison" or ("%d wins in %d cases"):format(w, n)
  )
end
local scores, category, summary, library, area, body, options, highlights =
  {}, {}, {}, {}, {}, {}, {}, {}
local headings = "<th>Workload group</th><th>Cases</th>"
for _, e in ipairs(comparisons) do
  if e ~= "tier1" or not engines.off then
    scores[#scores + 1] = headline(e)
  end
  headings = headings .. "<th>" .. (e == "pgo" and "PGO gain" or "vs " .. names[e]) .. "</th>"
end
local function groupRow(name, group, metric, filter)
  if not group then
    return ""
  end
  local title = escape(name)
  if filter then
    title = ('<a class="jump" href="#cases" data-filter="%s">%s</a>'):format(escape(filter), title)
  end
  local s = "<tr><td>" .. title .. "</td><td>" .. #group .. "</td>"
  for _, e in ipairs(comparisons) do
    local x, w, n = stat(group, e, metric)
    s = s .. ("<td>%s<small>%s</small></td>"):format(tag(x), n > 0 and (w .. "/" .. n) or "")
  end
  return s .. "</tr>"
end
for _, item in ipairs({
  { "Late batches", ids },
  { "Early batch", run.batches > 1 and ids or nil, "early" },
  { "First invocation", ids, "first" },
  { "Common subset", sets.Portable },
  { "Lua 5.5 only", sets["Lua 5.5 only"] },
  { "PGO training", sets.train },
  { "Development holdout", sets.holdout },
  { "Evaluation", sets.evaluation },
  { "All outside training", sets.reserved },
}) do
  summary[#summary + 1] = groupRow(table.unpack(item))
end
local weighted = "<tr><td>Equal category weight</td><td>" .. #ids .. "</td>"
for _, e in ipairs(comparisons) do
  local means = {}
  for _, key in ipairs(keys(cats)) do
    means[#means + 1] = stat(cats[key], e)
  end
  weighted = weighted .. "<td>" .. tag(geomean(means)) .. "</td>"
end
summary[#summary + 1] = weighted .. "</tr>"
for _, k in ipairs(keys(cats)) do
  local label = labels[k] or k
  options[#options + 1] = ('<option value="%s">%s</option>'):format(k, label)
  category[#category + 1] = groupRow(label, cats[k], nil, k .. "/")
end
for _, k in ipairs(keys(areas)) do
  area[#area + 1] = groupRow(k, areas[k], nil, k .. "/")
end
for _, k in ipairs(keys(libs)) do
  library[#library + 1] =
    groupRow(k, libs[k], nil, k == "lua-bint" and "libraries/bint/" or k .. "_")
end
local function micros(t)
  return t and ("%.3f"):format(t * 1e6) or "—"
end
local function cell(d)
  return "<td>" .. micros(d and d.warm) .. "</td>"
end
for _, id in ipairs(ids) do
  local r = rows[id]
  local g, n = id:match("^(.+)/([^/]+)$")
  local t = ('<tr data-id="%s" data-split="%s" data-trend="%s"><td><button class="inspect">%s</button><small>%s · %s</small></td>'):format(
    id,
    r.split,
    r.data.qlua.trend or "",
    n,
    g,
    r.split
  )
  t = t .. cell(r.data.qlua) .. ("<td>%.1f%%</td>"):format(r.data.qlua.mad * 100)
  for _, e in ipairs(comparisons) do
    local d = r.data[e]
    local x = stat({ id }, e)
    t = t .. cell(d) .. "<td>" .. tag(x) .. "</td>"
  end
  body[#body + 1] = t .. "</tr>"
end
local columns = { "Case", "QLua µs", "MAD" }
for _, e in ipairs(comparisons) do
  columns[#columns + 1] = names[e] .. " µs"
  columns[#columns + 1] = e == "pgo" and "PGO gain" or "vs " .. names[e]
end
for i, k in ipairs(columns) do
  columns[i] = ('<th><button data-col="%d">%s ↕</button></th>'):format(i - 1, k)
end
local function finding(title, group, e, detail, metric)
  if not group then
    return
  end
  local x = stat(group, e, metric)
  if not x then
    return
  end
  highlights[#highlights + 1] = ("<article><b>%s</b><h3>%s</h3><p>%s</p></article>"):format(
    ratio(x),
    title,
    detail
  )
end
if engines.luajit then
  finding(
    "First invocation vs LuaJIT",
    ids,
    "luajit",
    "The warmed result for the same eligible cases is "
      .. ratio(stat(ids, "luajit"))
      .. ". Track compilation latency separately from steady throughput.",
    "first"
  )
end
if engines.tier1 then
  local lost, won, eligible = 0, 0, 0
  for _, id in ipairs(ids) do
    local x = stat({ id }, "tier1")
    if x > 1.10 then
      won = won + 1
    end
    if x < 0.90 then
      lost = lost + 1
    end
    eligible = eligible + 1
  end
  finding(
    "Both tiers vs Tier 1",
    ids,
    "tier1",
    ("Across %d cases, %d crossed 1.10× and %d fell below 0.90×. Inspect the slower group for expensive compilation and lost specializations."):format(
      eligible,
      won,
      lost
    )
  )
end
finding(
  "PGO on reserved workloads",
  sets.reserved,
  "pgo",
  (
    sets.train
      and "The same comparison on training cases is " .. ratio(stat(sets.train, "pgo")) .. ". "
    or ""
  )
    .. "This group combines holdout and evaluation. It is public and shares some algorithms with training."
)
local trends = {}
for _, k in ipairs({ "warming", "level", "variable", "degrading" }) do
  local titles = {
    warming = "Warming up",
    level = "No large shift",
    variable = "Variable tail",
    degrading = "Degrading",
  }
  trends[#trends + 1] = ('<button data-view="%s"><b>%d</b>%s</button>'):format(
    k,
    #(sets[k] or {}),
    titles[k]
  )
end
local function ranking()
  if not engines.luajit then
    return ""
  end
  local a = {}
  for _, name in ipairs(keys(areas)) do
    local x, w, n = stat(areas[name], "luajit")
    if n >= 4 then
      a[#a + 1] = { x = x, name = name, n = n }
    end
  end
  table.sort(a, function(x, y)
    if x.x == y.x then
      return x.name < y.name
    end
    return x.x > y.x
  end)
  if #a < 6 then
    return ""
  end
  local blocks = {}
  for side = 1, 2 do
    local part = {}
    for k = 1, math.min(5, #a // 2) do
      local v = a[side == 1 and k or #a + 1 - k]
      part[#part + 1] = ('<a class="jump" href="#cases" data-filter="%s/"><span>%s <small>· %d</small></span>%s</a>'):format(
        v.name,
        v.name,
        v.n,
        tag(v.x)
      )
    end
    blocks[#blocks + 1] = ('<div class="panel rank"><h3>%s</h3>%s</div>'):format(
      side == 1 and "Highest ratios" or "Lowest ratios",
      block(part)
    )
  end
  return '<h3>QLua vs LuaJIT by area</h3><p>Late-batch speedups for areas with at least four matched cases. The count beside each area shows its coverage.</p><div class="duo ranks">'
    .. block(blocks)
    .. "</div>"
end
local function grouped(n)
  return (tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
-- Summarize changes within a process separately from dispersion across rounds.
local function stability()
  if run.batches < 3 then
    return ""
  end
  local lines = {}
  local labels = { "qlua", table.unpack(comparisons) }
  for _, e in ipairs(labels) do
    local counts = { level = 0, warming = 0, degrading = 0, variable = 0 }
    local shifts, noise = {}, 0
    for _, id in ipairs(ids) do
      local a = rows[id].data[e]
      if a then
        counts[a.trend] = counts[a.trend] + 1
        shifts[#shifts + 1] = 1 / a.drift
        if a.mad > 0.05 then
          noise = noise + 1
        end
      end
    end
    lines[#lines + 1] = ("<tr><td>%s</td><td>%d</td><td>%s</td><td>%d</td><td>%d</td><td>%d</td><td>%d</td><td>%d</td></tr>"):format(
      names[e] or "QLua",
      #shifts,
      tag(geomean(shifts)),
      counts.warming,
      counts.level,
      counts.variable,
      counts.degrading,
      noise
    )
  end
  return [[<details class="panel stability"><summary>Compare warmup behavior across engines</summary>
  <p>Speed change divides early time by late time on each engine’s eligible workloads. A ratio above 1× means later batches were faster. The final column counts high variation between processes.</p>
  <div class="scroll mini"><table><thead><tr><th>Engine</th><th>Cases</th><th>Speed change</th><th>Warming</th><th>No large shift</th><th>Variable tail</th><th>Degrading</th><th>MAD &gt; 5%</th></tr></thead><tbody>]] .. block(
    lines
  ) .. "</tbody></table></div></details>"
end
local function slowdowns()
  local candidates = {}
  for _, id in ipairs(sets.degrading or {}) do
    if rows[id].data.qlua.drift > 1 then
      candidates[#candidates + 1] = id
    end
  end
  if #candidates == 0 then
    return ""
  end
  table.sort(candidates, function(a, b)
    local x, y = rows[a].data.qlua.drift, rows[b].data.qlua.drift
    if x == y then
      return a < b
    end
    return x > y
  end)
  local head = "<th>Workload</th><th>Early µs</th><th>Late µs</th><th>Late / early time</th>"
  local peers, lines = {}, {}
  for _, e in ipairs({ "tier1", "luajit" }) do
    if engines[e] then
      peers[#peers + 1] = e
      head = head .. "<th>vs " .. names[e] .. "</th>"
    end
  end
  for i = 1, math.min(6, #candidates) do
    local id = candidates[i]
    local q = rows[id].data.qlua
    local line = ('<tr><td><button class="inspect" data-open="%s">%s</button></td><td>%s</td><td>%s</td><td><strong class="down">%s</strong></td>'):format(
      id,
      id,
      micros(q.early),
      micros(q.warm),
      ratio(q.drift)
    )
    for _, e in ipairs(peers) do
      line = line .. "<td>" .. tag(stat({ id }, e)) .. "</td>"
    end
    lines[i] = line .. "</tr>"
  end
  return [[<div class="summary"><h3>Largest QLua slowdowns within a process</h3>
<p class="note">Among cases flagged as degrading, a larger late / early time ratio means a larger slowdown. Peer comparisons use late speedups. Open a workload to inspect its timeline. Calibration can hide transitions that occur before the early batch.</p>
<div class="panel scroll mini"><table><thead><tr>]] .. head .. "</tr></thead><tbody>" .. block(
    lines
  ) .. "</tbody></table></div></div>"
end
local stamp, host = headers[1]:match("^(%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d):%d%dZ (.+)$")
local cards, experiments, files, nav, css, js = "", "", "", "", "", ""
if research then
  names.qlua = "QLua"
  cards, experiments, files = dofile(templateDir .. "evidence.lua")({
    dir = templateDir,
    path = research .. "/",
    run = run,
    read = read,
    load = loadResults,
    ratio = ratio,
    tag = tag,
    stat = stat,
    grouped = grouped,
    geomean = geomean,
    names = names,
  })
  nav = '<a href="#research">Experiments</a>'
  css = read(templateDir .. "evidence.css")
  js = read(templateDir .. "evidence.js")
end
local hwNav, hardware, hwData = "", "", ""
if metrics then
  names.qlua = "QLua"
  hwNav = '<a href="#hardware">Hardware</a>'
  hardware, hwData = dofile(templateDir .. "hardware.lua")(metrics, names, grouped, geomean, ratio)
  js = js .. "\n" .. read(templateDir .. "hardware.js")
  css = css .. "\n" .. read(templateDir .. "hardware.css")
end
local values = {
  HWNAV = hwNav,
  HARDWARE = hardware,
  HWDATA = hwData,
  COSTCLOCK = trace:find("\n# stats_clock process-cpu\n", 1, true)
      and "The instrumented build measures compilation in process CPU milliseconds."
    or trace:find("\n# stats ", 1, true) and "The legacy instrumented build reports elapsed compilation time including scheduling delays."
    or "Compiler timing requires an instrumented build.",
  CARDS = cards,
  RESEARCH = experiments,
  FILES = files,
  NAV = nav,
  TITLE = escape(stamp and (host .. " · " .. stamp:gsub("T", " ") .. " UTC") or headers[1]),
  TOTAL = #ids,
  ROUNDS = run.rounds,
  BATCHES = grouped(run.tests * run.rounds * run.batches),
  PROCESSES = grouped(run.tests * run.rounds),
  WINDOW = run.batches,
  EVALUATION = #(sets.evaluation or {}),
  TRENDS = run.batches > 1 and block(trends) or "",
  RANKING = ranking(),
  STABILITY = stability(),
  SLOWDOWNS = slowdowns(),
  AREAS = #keys(areas),
  CATEGORIES = #keys(cats),
  TRAIN = #(sets.train or {}),
  HOLDOUT = #(sets.holdout or {}),
  MODERN = #(sets["Lua 5.5 only"] or {}),
  ELIGIBLE = #(sets.Portable or {}),
  SCORES = block(scores),
  ROWS = block(body),
  GROUPHEAD = headings,
  COLUMNS = block(columns),
  SUMMARY = block(summary),
  CATS = block(category),
  LIBS = block(library),
  AREAROWS = block(area),
  OPTIONS = block(options),
  HIGHLIGHTS = block(highlights),
  TRACE = trace,
  THRESHOLDS = series,
  STUDY = study,
  SWEEP = sweep,
  META = escape(block(headers) .. "\n" .. block(extraHeaders)),
  RAW = run.raw,
  CSS = read(templateDir .. "style.css") .. "\n" .. css,
  JS = read(templateDir .. "explore.js") .. "\n" .. js,
}
local page = read(templateDir .. "layout.html"):gsub("@@([A-Z]+)@@", function(k)
  return tostring(assert(values[k], k))
end)
io.write(page)
