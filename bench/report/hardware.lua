-- The static summary also works with scripting disabled. Hand the explorer
-- the very same per-process medians used by the command-line comparison.
return function(m, names, grouped, geomean, ratio)
  local keys = { "cpu_us", "cycles", "instructions", "peak_kib", "cache_misses", "branch_misses" }
  local html = [[<section id="hardware">
<p class="eyebrow">Equal work &nbsp; / &nbsp; Resource use</p>
<h2>What does each call cost?</h2>
<p>]] .. grouped(m.count) .. " fresh " .. (m.count == 1 and "process" or "processes") .. " · " .. m.rounds .. (m.rounds == 1 and " round" or " rounds") .. " · " .. #m.ids .. (#m.ids == 1 and " workload" or " workloads") .. [[. Each engine warms up and runs the same number of calls for a given workload. This separate experiment leaves the throughput rankings unchanged.</p>]]
  if m.backend == "perf" then
    html = html
      .. ("<p class='note'>%s processes supplied all five user-mode counters at ≥95%% running time. %s fell below that threshold. %s batches took under 1 ms of CPU time, where boundary overhead matters most.</p>"):format(
        grouped(m.complete),
        grouped(m.low),
        grouped(m.short)
      )
  elseif m.backend == "hyperfine" then
    html = html
      .. ("<p class='note'>Hyperfine %s · %s processes supplied all five counters. Event counts cover the entire process including startup, warmup and verification. CPU time per call still comes from the measured batch. The explorer also shows process CPU time and peak RSS through exit. Event running percentages are unavailable.</p>"):format(
        m.version,
        grouped(m.complete)
      )
  else
    html = html
      .. "<p class='note'>CPU and memory only. Hardware counters were disabled or unavailable.</p>"
  end
  local options, lines, summary = {}, {}, {}
  for _, e in ipairs(m.engines) do
    options[#options + 1] = ('<option value="%s">%s</option>'):format(e, names[e])
    local ratios = {}
    for _, k in ipairs(keys) do
      ratios[k] = {}
    end
    for _, id in ipairs(m.ids) do
      local row = m.rows[id]
      local a, q = row.engines[e], row.engines.qlua
      if a then
        local s = { id, e, row.calls, row.cpu, row.pmu or "-" }
        for _, k in ipairs(m.keys) do
          s[#s + 1] = a.stats[k] or "-"
        end
        lines[#lines + 1] = table.concat(s, "\t")
        if e ~= "qlua" and q then
          for _, k in ipairs(keys) do
            local x, y = a.stats[k], q.stats[k]
            if x and y and x > 0 and y > 0 then
              table.insert(ratios[k], x / y)
            end
          end
        end
      end
    end
    if #ratios.cpu_us > 0 then
      local tr = "<tr><th>" .. names[e] .. "</th>"
      for _, k in ipairs(keys) do
        local r = ratios[k]
        tr = tr
          .. "<td><b>"
          .. ratio(geomean(r))
          .. "</b> <small>"
          .. (#r > 0 and #r or "")
          .. "</small></td>"
      end
      summary[#summary + 1] = tr .. "</tr>"
    end
  end
  if #summary > 0 then
    html = html
      .. [[<div class="panel scroll mini"><table><thead><tr><th>Peer ÷ QLua</th><th>CPU time</th><th>Cycles</th><th>Instructions</th><th>Peak RSS</th><th>Cache misses</th><th>Branch misses</th></tr></thead><tbody>]]
      .. table.concat(summary)
      .. [[</tbody></table></div>
<p class="note">Above 1× means QLua used less, including in the PGO row. Each cell gives the geometric mean of positive matched ratios and the number of pairs. Zero counts remain visible below.</p>]]
  end
  html = html
    .. [[<div class="enhanced panel hw-panel">
<div class="controls"><label>Engine<select id="hw-engine">]]
    .. table.concat(options)
    .. [[</select></label><label>Divide by<select id="hw-base"><option value="">Show values</option>]]
    .. table.concat(options)
    .. [[</select></label>
<label class="query">Workload or area<input type="search" placeholder="Try sorting or json" id="hw-search"></label>
<button class="outline" id="export-hw">Raw metrics TSV ↓</button></div>
<div id="hw-count" aria-live="polite"></div><div class="scroll mini" id="hw-grid"></div></div>
<p class="note">Select a workload to compare all engines. ]]
    .. (m.backend == "hyperfine" and "All hardware counts are per process." or "CPU time and event counts are per call.")
    .. [[ Peak resident memory includes startup, loading and warmup. IPC means instructions per cycle. Cache and branch MPKI show the respective misses per thousand instructions. Cache events depend on the processor. Each value is the median of all rounds. A dash means an unavailable or undefined value.</p></section>]]
  return html,
    '<script type="text/plain" id="counter-raw">'
      .. m.raw
      .. '</script>\n<script type="text/plain" id="counter-medians">'
      .. table.concat(m.keys, "\t")
      .. "\n"
      .. table.concat(lines, "\n")
      .. "</script>"
end
