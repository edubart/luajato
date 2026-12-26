-- Do close relatives of the training set change our interpretation?
return function(x)
  local audit = x.read(x.path .. "audit.tsv")
  local counts = x.read(x.path .. "counts.tsv")
  local coverage = x.read(x.path .. "coverage.tsv")
  local dir = x.dir .. "../diversity/"
  local expectedAudit <close> = assert(io.tmpfile())
  local expectedCoverage <close> = assert(io.tmpfile())
  local samples, edges =
    dofile(dir .. "summarize.lua")(dir, x.path .. "counts.tsv", expectedAudit, expectedCoverage)
  assert(
    expectedAudit:seek("set", 0) and expectedAudit:read("a") == audit,
    "nearest neighbor audit disagrees with raw counts"
  )
  assert(
    expectedCoverage:seek("set", 0) and expectedCoverage:read("a") == coverage,
    "coverage disagrees with raw counts"
  )
  local unseen, observations, noNew = 0, 0, 0
  for _, s in ipairs(samples) do
    if s.split == "evaluation" then
      observations = observations + s.total - 1
      local previous = unseen
      for _, k in ipairs(s.keys) do
        if edges[k].train == 0 then
          unseen = unseen + s.frequencies[k]
        end
      end
      if previous == unseen then
        noNew = noNew + 1
      end
    end
  end
  local header = assert(audit:match("^(# suite %x+\n# vm %x+\n# profiler %x+\n)"))
  assert(
    audit:match("^# suite (%x+)") == x.run.suite
      and counts:sub(1, #header) == header
      and coverage:sub(1, #header) == header,
    "mismatched opcode audit"
  )
  local total, observed = audit:match("# opcodes=(%d+) observed=(%d+)")
  local pairs, train, eval, unique =
    audit:match("# bigrams=(%d+) train=(%d+) evaluation=(%d+) evaluation_new=(%d+)")
  local seen, sorted = {}, {}
  local full = {}
  local subgroups = {
    { "Training", {} },
    { "Development holdout", {} },
    { "Evaluation", {} },
    { "Evaluation · similarity below 0.70", {} },
    { "Evaluation · below 0.60", {} },
    { "Evaluation · below 0.50", {} },
  }
  for line in audit:gmatch("[^\n]+") do
    if not line:match("^# ") and not line:match("^case\t") then
      local id, split, dispatch, ops, edges, nearest, dist, other, sim, dom, percent, calls =
        line:match(
          "^([%w_/%-]+)\t(%a+)\t(%d+)\t(%d+)\t(%d+)\t([%w_/%-]+)\t([%d.]+)\t([%w_/%-]+)\t([%d.]+)\t([%u%d_]+)\t([%d.]+)\t(%d+)$"
        )
      local v = tonumber(dist)
      assert(
        v
          and v >= 0
          and v <= 1
          and not seen[id]
          and id ~= nearest
          and id ~= other
          and x.run.rows[id].split == split
          and x.run.rows[nearest].split == "train"
          and x.run.rows[other],
        "invalid audit row"
      )
      seen[id] = v
      local group = split == "train" and 1 or split == "holdout" and 2 or 3
      table.insert(subgroups[group][2], id)
      if split == "evaluation" then
        for j, t in ipairs({ 0.7, 0.6, 0.5 }) do
          if v < t then
            table.insert(subgroups[j + 3][2], id)
          end
        end
      end
      sorted[#sorted + 1] = {
        x.inspect(id),
        split,
        ("%.3f"):format(v),
        x.inspect(nearest),
        ops,
        edges,
        x.grouped(dispatch),
        dom .. " " .. ("%.1f%%"):format(tonumber(percent)),
        x.grouped(calls),
      }
    end
  end
  assert(
    #sorted == #x.run.ids and tonumber(audit:match("\n# cases=(%d+)\n$")) == #sorted,
    "missing dispatch profiles"
  )
  for _, sub in ipairs(subgroups) do
    local group = sub[2]
    if #group > 0 then
      local similarities = {}
      for _, id in ipairs(group) do
        table.insert(similarities, seen[id])
      end
      local mean, w, n = x.stat(group, "luajit")
      table.insert(
        full,
        {
          sub[1],
          #group,
          ("%.3f"):format(x.median(similarities)),
          x.tag(x.stat(group, "stock")),
          x.tag(mean),
          n,
          x.tag(x.stat(group, "pgo")),
        }
      )
    end
  end
  table.sort(sorted, function(a, b)
    if a[2] ~= b[2] then
      return a[2] < b[2]
    end
    if a[3] ~= b[3] then
      return a[3] > b[3]
    end
    return a[1] < b[1]
  end)
  local lead = ([[<h3>How different are evaluation cases from training?</h3>
 <p>A separate stock Lua 5.5.1 build observed %s of %s named opcodes and %s distinct consecutive opcode pairs. Training covered %s pairs. Of %s seen in evaluation, <b>%s were absent from training</b>. The table recomputes late-batch scores at successively lower limits on similarity to training.</p>]]):format(
    observed,
    total,
    x.grouped(pairs),
    x.grouped(train),
    x.grouped(eval),
    unique
  )
  local detail =
    [[<p class="note">We counted the second checked invocation, excluding fixture setup and the worker’s scalar checks. The Bhattacharyya coefficient compares normalized pair frequencies. Zero means disjoint profiles, one means identical frequencies. Each case uses its closest training neighbor, excluding itself. The filters are exploratory and nested. Similarity cannot establish independence. Native functions, GC behavior, data and generated code may differ even at 1.0.</p><h3>Closest training neighbors</h3>]]
  return "Training overlap",
    unique .. " pairs",
    "seen in evaluation but absent from training",
    lead
      .. ("<p>Counting how frequently the VM executes each pair, %s of %s evaluation transitions (%.2f%%) were unseen in training. %d evaluation cases introduced no new pairs. A different mix of familiar operations can still exercise a new code path.</p>"):format(
        x.grouped(unseen),
        x.grouped(observations),
        100 * unseen / observations,
        noNew
      )
      .. x.table(
        { "Group", "Cases", "Median similarity", "vs Lua 5.5", "vs LuaJIT", "LuaJIT cases", "PGO gain" },
        full
      )
      .. detail
      .. x.table(
        {
          "Case",
          "Split",
          "Similarity",
          "Nearest in training",
          "Opcodes",
          "Pairs",
          "Dispatches",
          "Dominant",
          "C calls",
        },
        sorted,
        true
      )
      .. '<div class="files">'
      .. x.attach("audit", audit, "Neighbors")
      .. x.attach("counts", counts, "Raw counts")
      .. x.attach("coverage", coverage, "Coverage")
      .. "</div>"
end
