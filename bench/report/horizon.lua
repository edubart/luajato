-- Every checkpoint includes the first call and all prior measured work.
return function(x)
  local list, areas = {}, {}
  for line in io.lines(x.dir .. "../longitudinal/panel.tsv") do
    local group, id = line:match("^(%w+)\t(%S+)$")
    local area = id:match("^(.+)/")
    assert(
      (group == "long" or group == "short") and not areas[area] and x.run.rows[id],
      "invalid fixed panel"
    )
    areas[area], list[id] = true, group
  end
  for _, id in ipairs(x.run.ids) do
    assert(areas[id:match("^(.+)/")], "unrepresented area " .. id)
  end
  local rows, files, entries, checkpoints = {}, {}, {}, {}
  local function totals(d, calls)
    local raw, values = {}, {}
    for i, t in ipairs(d.series) do
      local sum = d.firstSamples[i]
      for j = 0, #t do
        sum = sum + (t[j] or 0) * calls
        raw[j] = raw[j] or {}
        raw[j][i] = sum
      end
    end
    for j = 0, #d.series[1] do
      values[j] = x.median(raw[j])
    end
    return values
  end
  local total, drop, gain = 0, 0, 0
  local driver
  for _, group in ipairs({ "short", "long" }) do
    local z = x.load(x.path .. group .. ".tsv")
    assert(
      z.suite == x.run.suite
        and z.batches == 96
        and z.calls == (group == "long" and 32 or 4)
        and z.rounds == 6
        and z.input == "fixed"
        and not z.raw:find("\n# threshold "),
      "inconsistent horizon schedule"
    )
    local hash = assert(z.raw:match("\n# driver (%x+)\n"))
    driver = driver or hash
    assert(hash == driver, "different longitudinal drivers")
    for _, e in ipairs({ "qlua", "tier1", "luajit" }) do
      assert(
        z.raw:match("\n# " .. e .. " [^\n]+ (%x+)\n") == x.executable(e),
        "different horizon executable"
      )
    end
    files[#files + 1] = x.attach(group, z.raw, group == "long" and "Long" or "Short")
    local scores = {}
    for _, j in ipairs({ 0, 1, 8, 32, 64, 96 }) do
      scores[j] = { tier1 = {}, luajit = {} }
    end
    for _, id in ipairs(z.ids) do
      local d = z.rows[id].data
      assert(
        list[id] == group
          and z.rows[id].split == x.run.rows[id].split
          and z.rows[id].compat == x.run.rows[id].compat,
        "horizon case mismatch"
      )
      list[id] = nil
      local q = totals(d.qlua, z.calls)
      local row = { x.inspect(id), 1 + z.calls * z.batches }
      for _, e in ipairs({ "tier1", "luajit" }) do
        if d[e] then
          local other = totals(d[e], z.calls)
          local last
          for j = 0, z.batches do
            if q[j] >= other[j] then
              last = j
            end
            if scores[j] and q[j] > 0 and other[j] > 0 then
              table.insert(scores[j][e], other[j] / q[j])
            end
          end
          row[#row + 1] = x.tag(other[z.batches] / q[z.batches])
          row[#row + 1] = not last and "1"
            or last == z.batches and "No lead"
            or tostring(1 + (last + 1) * z.calls)
          if e == "luajit" then
            total = total + 1
            if q[0] < other[0] and q[z.batches] >= other[z.batches] then
              drop = drop + 1
            end
            if q[0] >= other[0] and q[z.batches] < other[z.batches] then
              gain = gain + 1
            end
          end
        else
          row[#row + 1] = "—"
          row[#row + 1] = "—"
        end
      end
      entries[#entries + 1] = ('<option value="%s">%s</option>'):format(id, id)
      rows[#rows + 1] = row
    end
    for _, e in ipairs({ "tier1", "luajit" }) do
      local row = { group .. " · vs " .. x.names[e], #scores[96][e] }
      for _, j in ipairs({ 0, 1, 8, 32, 64, 96 }) do
        row[#row + 1] = x.tag(x.geomean(scores[j][e]))
          .. "<small>"
          .. (1 + z.calls * j)
          .. (j == 0 and " call" or " calls")
          .. "</small>"
      end
      checkpoints[#checkpoints + 1] = row
    end
  end
  assert(not next(list), "missing horizon workload")
  table.sort(entries)
  local lead = ([[<h3>How many invocations does QLua need to pull ahead?</h3>
 <p>At the first call, compilation can cost more than it saves. Of %d workloads shared with LuaJIT, %d went from a tie or deficit to a cumulative lead. The reverse happened in %d. The clock includes all calls from the first, with no calibration. Compare only within each panel.</p>]]):format(
    total,
    gain,
    drop
  )
  local chart = [[<div class="panel timeline enhanced"><div class="controls"><label class="query">Workload<select id="life-case">]]
    .. table.concat(entries)
    .. [[</select></label><label>Metric<select id="life-mode"><option value="total">Cumulative CPU time</option><option value="window">Block cost per call</option></select></label><label>Process<select id="life-round"><option value="0">Median of six</option>]]
  for i = 1, 6 do
    chart = chart .. ("<option>%d</option>"):format(i)
  end
  chart = chart
    .. [[</select></label></div><div id="life-plot"></div><p class="note" id="life-label"></p></div>]]
  return "Call budgets",
    #rows .. " areas",
    gain .. " turn early deficits or ties into leads vs LuaJIT",
    lead .. x.table(
      { "Panel", "Matched", "First", "Block 1", "Block 8", "Block 32", "Block 64", "Block 96" },
      checkpoints
    ) .. chart .. [[<p class="note">A frozen panel samples one workload per area. Long uses 32 calls per block for a seeded draw from cases costing up to 800 µs on reference stock Lua. Short uses four calls per block for the cheapest case in every other area. Each checkpoint compares the medians of six process totals. Lead from is the earliest observed call count after which QLua leads at every remaining checkpoint, through this run only. It may lose that lead later.</p>]] .. x.table(
      { "Workload", "Calls", "vs Tier 1", "Lead from", "vs LuaJIT", "Lead from" },
      rows,
      true
    ) .. '<div class="files">' .. table.concat(files) .. "</div>"
end
