return function(x)
  local load = dofile(x.dir .. "../sessions/results.lua")
  local dispatch = dofile(x.dir .. "../sessions/dispatch-results.lua")
  local function mean(arr)
    local s = 0
    for _, v in ipairs(arr) do
      s = s + v
    end
    return s / #arr
  end
  local function p95(arr)
    local t = { table.unpack(arr) }
    table.sort(t)
    return t[math.ceil(#t * 0.95)]
  end
  local function allPhases(t, data)
    local sum = 0
    for _, name in ipairs(data.phases) do
      sum = sum + mean(t[name])
    end
    return sum / #data.phases
  end
  local summary, details, ablation, downloads, labels = {}, {}, {}, {}, {}
  local main, source, primary
  for index, folder in ipairs({ "", "replication/" }) do
    local path = x.path .. folder
    local a, b = load(path .. "sessions.tsv", path .. "control.tsv", x.run)
    local d = dispatch(path .. "dispatch.tsv", a, x.run, b)
    local driver = d.raw:match("\n# driver (%x+)")
    if main then
      assert(
        a.seed ~= main.seed
          and a.windows == main.windows
          and a.rounds == main.rounds
          and table.concat(a.engines) == table.concat(main.engines)
          and source == driver
          and a.raw:match("\n# suite (%x+)") == main.raw:match("\n# suite (%x+)"),
        "inconsistent session replication"
      )
    else
      main, source = a, driver
    end
    local function across(f)
      local t = {}
      for i = 1, a.rounds do
        t[i] = f(i)
      end
      return x.median(t)
    end
    local label = (index == 1 and "Original" or "Repeat") .. " · CPU " .. a.cpu
    labels[index] = label
    local rows, ratio, baseline, adjusted = {}, {}, {}, {}
    for _, s in ipairs(a.scenarios) do
      local totals, rest = {}, {}
      for _, e in ipairs(a.engines) do
        local exp, control = a.rows[s][e], b.rows[s][e]
        local row = { s, x.names[e] }
        for _, phase in ipairs(a.phases) do
          local function summarize(stat)
            return across(function(i)
              return stat(exp[i][phase])
            end)
          end
          row[#row + 1] = ("%.2f <small>%.2f</small>"):format(summarize(mean), summarize(p95))
        end
        totals[e] = across(function(i)
          return allPhases(exp[i], a)
        end)
        rest[e] = across(function(i)
          return allPhases(control[i], b)
        end)
        row[#row + 1] = ("%.2f"):format(totals[e])
        row[#row + 1] = e == "qlua" and "—" or x.tag(totals[e] / totals.qlua)
        row[#row + 1] = e == "qlua" and "—" or x.tag(rest[e] / rest.qlua)
        local function change(data, i)
          return mean(data[i]["return"]) / mean(data[i].steady)
        end
        local impact = across(function(i)
          return change(exp, i) / change(control, i)
        end)
        if s == "simulation" then
          adjusted[e] = impact
        end
        row[#row + 1] = ("%.2f×"):format(impact)
        rows[#rows + 1] = row
      end
      ratio[#ratio + 1] = totals.luajit / totals.qlua
      baseline[#baseline + 1] = rest.luajit / rest.qlua
    end
    local overall = x.geomean(ratio)
    primary = primary or overall
    summary[index] = {
      label,
      a.seed,
      x.tag(x.geomean(baseline)),
      x.tag(overall),
      x.ratio(adjusted.qlua),
      x.ratio(adjusted.luajit),
    }
    details[index] = x.table(
      {
        "Application",
        "Engine",
        "Steady",
        "Surge",
        "Mixed",
        "Return",
        "Full µs",
        "QLua vs engine",
        "Control vs engine",
        "Adjusted return",
      },
      rows
    )
    for _, e in ipairs(d.engines) do
      local row = { label, x.names[e] }
      for _, key in ipairs({ "wide", "shared", "typed", "native" }) do
        local data = d.rows[e][key]
        row[#row + 1] = ("%.2f× <small>%.2f–%.2f</small>"):format(
          x.median(data),
          math.min(table.unpack(data)),
          math.max(table.unpack(data))
        )
      end
      ablation[#ablation + 1] = row
    end
    local prefix = index == 1 and "" or "repeat-"
    downloads[index] = '<div class="files">'
      .. label
      .. x.attach(prefix .. "sessions", a.raw, "Variable")
      .. x.attach(prefix .. "control", b.raw, "Control")
      .. x.attach(prefix .. "dispatch", d.raw, "Dispatch")
      .. "</div>"
  end
  local n = #main.scenarios * main.rounds * #main.engines * 2 * 4 * main.windows * main.requests
  local lead = [[<h3>What happens when the request mix changes?</h3>
 <p>Four synthetic applications keep the heap, JIT and application state alive. After the steady, surge and mixed phases each process replays its initial requests. A matched control repeats steady requests throughout. The first two ratio columns compare QLua with LuaJIT across the four apps. The last two show adjusted return cost in the simulation alone. Higher return cost is worse.</p>]] .. x.table(
    { "Session run", "Initial seed", "Steady control", "Changing stream", "QLua return", "LuaJIT return" },
    summary
  ) .. ([[<p class="note">Each run independently checked %s complete responses after timing. The measurements include retaining responses in memory and exclude generating fixtures and network I/O. Each run uses %d matched seeds. Compare engines within a run. CPU assignments and seeds may both change in the repeat. Do not attribute differences from the primary score to workload mix alone.</p>]]):format(
    x.grouped(n),
    main.rounds
  )
  local opts = {}
  for _, s in ipairs(main.scenarios) do
    opts[#opts + 1] = ("<option%s>%s</option>"):format(s == "simulation" and " selected" or "", s)
  end
  local chart = [[<div class="panel timeline enhanced"><div class="controls"><label>Application<select id="activity">]]
    .. table.concat(opts)
    .. [[</select></label>
 <label>Engine<select id="app-engine">]]
  for _, e in ipairs(main.engines) do
    chart = chart .. ('<option value="%s">%s</option>'):format(e, x.names[e])
  end
  chart = chart
    .. [[</select></label><label>Run<select id="app-set"><option value="">]]
    .. labels[1]
    .. [[</option><option value="repeat-">]]
    .. labels[2]
    .. [[</option></select></label><label>Process<select id="app-round"></select></label></div><div id="app-plot"></div><p id="app-label" class="note"></p></div>]]
  local p = [[<h3>Which change leaves a lasting cost?</h3>
 <p>The separate simulation replay grows from 96 to 320 actors and returns to 96. The first three variants preserve the same calculations and outputs while changing the classes or methods seen at one call site. The fourth uses the original delegating methods and its own control. Compare both tiers with Tier 1 alone. Differences can guide compiler investigation but cannot identify the responsible guard.</p>
 <p class="note">Each cell divides return / initial time by that ratio in the matched steady control. Values show the median and range across seeds. Above 1× means extra relative cost after the workload changed.</p>]] .. x.table(
    { "Run", "QLua mode", "One class", "Three classes, one method", "Three methods", "Original methods" },
    ablation
  ) .. ([[<h3>Application detail</h3><p class="note">Phase columns show mean CPU µs per request followed by the 95th percentile of %d window averages (%d requests each). Both statistics and the full-session mean use medians across seeds. Window tails smooth individual outliers. Speedups compare full sessions. Adjusted return uses the same within-seed calculation as the simulation replay. Application state, GC and compilation can all contribute.</p>]]):format(
    main.windows,
    main.requests
  )
  for i, label in ipairs(labels) do
    p = p
      .. ('<details class="panel stability"%s><summary>%s</summary>%s</details>'):format(
        i == 1 and " open" or "",
        label,
        details[i]
      )
  end
  return "Live sessions",
    x.ratio(primary),
    "vs LuaJIT across four applications",
    lead .. chart .. p .. table.concat(downloads)
end
