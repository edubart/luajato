-- Bind optional measurements to the primary run before embedding them.
-- A report can always be regenerated from the saved TSVs alone.
return function(run, input, loadResults, dir)
  local paths, variants, scripts = {}, {}, {}
  for i = 2, #arg, 2 do
    local name = arg[i]:match("^%-%-(%w+)$")
    assert(
      (
        name == "diagnostics"
        or name == "thresholds"
        or name == "sweep"
        or name == "research"
        or name == "metrics"
      )
        and arg[i + 1]
        and not paths[name],
      "expected [--diagnostics file] [--metrics file] [--thresholds file [--sweep file ...]] [--research dir]"
    )
    if name == "sweep" then
      variants[#variants + 1] = arg[i + 1]
    else
      paths[name] = arg[i + 1]
    end
  end
  assert(#variants == 0 or paths.thresholds, "--sweep requires --thresholds")
  local trace, series = "", ""
  local thresholdInfo = ""
  local headers = {}
  if paths.research then
    assert(
      paths.diagnostics and paths.thresholds and #variants >= 2,
      "research report requires diagnostics and both threshold controls"
    )
    headers[#headers + 1] = "Host snapshot (separate observation, see UTC time)"
    local f <close> = assert(io.open(paths.research .. "/environment.txt"))
    headers[#headers + 1] = f:read("a")
  end
  local digest, metrics
  if paths.metrics or paths.diagnostics then
    local pipe = assert(io.popen("sha256sum < '" .. input:gsub("'", "'\\''") .. "'"))
    digest = assert(pipe:read("l")):match("^%x+")
    assert(pipe:close())
  end
  if paths.metrics then
    metrics =
      dofile(dir .. "../metrics/results.lua").load(paths.metrics, run, digest, paths.research)
    for h in ("\n" .. metrics.raw):gmatch("\n# ([^\n]+)") do
      if h:match("^passed=") then
        break
      end
      headers[#headers + 1] = "Counters · " .. h
    end
  end
  if paths.diagnostics then
    local f <close> = assert(io.open(paths.diagnostics))
    trace = f:read("a")
    assert(not trace:find("<", 1, true), "invalid diagnostic text")
    assert(
      digest and trace:match("\n# replay (%x+)\n") == digest,
      "diagnostics belong to a different time run"
    )
    local columns = dofile(dir .. "../runner/diagnostics.lua").header
    local found, seen, count, done = false, {}, 0, false
    for line in trace:gmatch("[^\n]+") do
      assert(not done, "unexpected data after diagnostic totals")
      if line == columns then
        assert(not found)
        found = true
      elseif line:match("^# passed=") then
        local passed = line:match("^# passed=(%d+) failed=0 skipped=0$")
        assert(tonumber(passed) == count and count > 0, "incomplete diagnostics")
        done = true
      elseif line:match("^# ") then
        assert(not found)
        headers[#headers + 1] = "Replay · " .. line:sub(3)
      else
        assert(found, "bad diagnostic columns")
        local t = {}
        for s in line:gmatch("[^\t]+") do
          t[#t + 1] = s
        end
        local id = t[1]
        assert(#t == 19 and run.rows[id] and not seen[id], "invalid diagnostic row")
        local spec = run.rows[id].data.qlua.schedule
        assert(
          tonumber(t[2]) == 1 + spec.warmup + spec.n * run.batches,
          "diagnostic call count mismatch"
        )
        for i = 2, #t do
          assert(
            i == 13 or t[i]:match("^%d+$") or (i == 3 or i >= 14) and t[i] == "-",
            "bad diagnostic counter"
          )
        end
        seen[id] = true
        count = count + 1
      end
    end
    assert(done, "missing diagnostic totals")
    assert(
      count == tonumber(trace:match("\n# rounds=1 [^\n]* cases=(%d+)\n"))
        and (not paths.research or count == #run.ids),
      "unexpected diagnostic coverage"
    )
    for _, key in ipairs({ "suite", "qlua", "protocol=" }) do
      local pattern = "\n# " .. key .. "([^\n]+)\n"
      local source = run.raw:match(pattern)
      assert(source and trace:match(pattern) == source, "diagnostic metadata mismatch for " .. key)
    end
    assert(
      trace:match("\n# threshold (%d+)\n") == run.raw:match("\n# threshold (%d+)\n"),
      "diagnostic threshold mismatch"
    )
  end
  if paths.thresholds then
    local other = loadResults(paths.thresholds)
    assert(
      other.suite
        and other.suite == run.suite
        and other.calls > 0
        and other.raw:match("\n# threshold (%d+)\n") == run.raw:match("\n# threshold (%d+)\n")
        and other.input == run.input
        and other.data == run.data,
      "incompatible fixed-call study"
    )
    for e in pairs(other.engines) do
      local key = "\n# " .. e .. " ([^\n]+)"
      local a = run.raw:match(key)
      assert(a and a == other.raw:match(key), "different executable for " .. e)
    end
    for _, id in ipairs(other.ids) do
      assert(run.rows[id], "unknown threshold case " .. id)
    end
    for _, h in ipairs(other.headers) do
      headers[#headers + 1] = "Fixed calls · " .. h
    end
    local seen = {}
    for _, path in ipairs(variants) do
      local variant = loadResults(path)
      local n = variant.raw:match("\n# threshold (%d+)\n")
      assert(
        n and not seen[n] and not other.raw:match("\n# threshold "),
        "expected a unique threshold and a default control"
      )
      seen[n] = true
      assert(
        variant.suite == other.suite
          and variant.input == other.input
          and variant.data == other.data
          and variant.calls == other.calls
          and variant.batches == other.batches
          and variant.rounds == other.rounds
          and #variant.ids == #other.ids
          and next(variant.engines) == "qlua"
          and next(variant.engines, "qlua") == nil,
        "incompatible threshold sweep"
      )
      for _, key in ipairs({ "qlua", "driver" }) do
        local pattern = "\n# " .. key .. " ([^\n]+)"
        local value = other.raw:match(pattern)
        assert(
          value and value == variant.raw:match(pattern),
          "different " .. key .. " for threshold sweep"
        )
      end
      for _, id in ipairs(other.ids) do
        local row = variant.rows[id]
        assert(row and row.cpu == other.rows[id].cpu, "mismatched CPU or missing case " .. id)
      end
      for _, h in ipairs(variant.headers) do
        headers[#headers + 1] = "Threshold " .. n .. " · " .. h
      end
      scripts[#scripts + 1] = '<script type="text/plain" data-threshold="'
        .. n
        .. '">'
        .. variant.raw
        .. "</script>"
    end
    series = other.raw
    thresholdInfo = ("%d cases · %d processes per engine and case · %d blocks of %d calls"):format(
      #other.ids,
      other.rounds,
      other.batches,
      other.calls
    )
  end
  for _, source in ipairs({ trace, series }) do
    local driver = source:match("\n# driver (%x+)\n")
    if driver and driver ~= run.raw:match("\n# driver (%x+)\n") then
      headers[#headers + 1] =
        "The timing run and a supplementary run used different driver revisions. Use the same driver for regression gates."
      break
    end
  end
  return trace, series, thresholdInfo, headers, table.concat(scripts, "\n"), paths.research, metrics
end
