-- Focused workload selection and compact summaries for experiment.sh.
local dir = (arg[0]:match("^(.*)/") or ".") .. "/"
-- Follow the same column-one M.name convention as catalog.lua. Shared
-- setup in a multi-case module cannot be attributed to a particular caller.
local function locations(c, needle)
  local hits, line, owner = {}, 0, nil
  for s in io.lines(c.file) do
    line = line + 1
    if c.kind == "" then
      owner = s:match("^function M%.([a-z0-9_]+)%(%s*%)") or owner
    else
      owner = c.name
    end
    if owner and not hits[owner] and s:find(needle, 1, true) then
      hits[owner] = line
    end
    if s:match("^end%f[%W]") then
      owner = nil
    end
  end
  return hits
end

local function discover(mode, split, limit, text)
  local selected, counts, matched = {}, {}, {}
  local files = {}
  if mode == "sample" then
    math.randomseed(assert(math.tointeger(arg[3]), "invalid sample seed"), 0)
  end
  for _, c in ipairs(dofile("catalog.lua")) do
    if split == "all" or c.split == split then
      local category, area = c.id:match("^([^/]+)/([^/]+)/")
      if mode == "sample" then
        -- One case per area, by reservoir sampling.
        local key = category .. "/" .. area
        counts[key] = (counts[key] or 0) + 1
        if math.random(counts[key]) == 1 then
          matched[key] = c.id
        end
      elseif mode == "select" then
        local keep = #arg == 2 -- No explicit targets means the whole selected split.
        for i = 3, #arg do
          local t = arg[i]
          if t == category or t == category .. "/" .. area or t == c.id then
            matched[t] = true
            keep = true
          end
        end
        if keep then
          selected[#selected + 1] = c.id
        end
      elseif mode == "find" and text == "" then
        counts[category] = (counts[category] or 0) + 1
        selected[#selected + 1] = c.id
      elseif mode ~= "find" or c.id:find(text, 1, true) then
        files[c.file] = files[c.file] or locations(c, mode == "find" and "" or text)
        local line = files[c.file][c.name]
        if line then
          selected[#selected + 1] = mode == "ids" and c.id or c.id .. "\t" .. c.file .. ":" .. line
        end
      end
    end
  end
  if mode == "sample" then
    for _, id in pairs(matched) do
      selected[#selected + 1] = id
    end
    table.sort(selected)
    print(table.concat(selected, "\n"))
  elseif mode == "select" then
    for i = 3, #arg do
      assert(
        matched[arg[i]],
        "No exact " .. split .. " target " .. arg[i] .. ". Use find for substrings."
      )
    end
    print(table.concat(selected, "\n"))
  elseif mode == "ids" then
    assert(#selected > 0, "No " .. split .. " cases contain " .. text)
    print(table.concat(selected, "\n"))
  elseif text == "" then
    local groups = {}
    for name, n in pairs(counts) do
      groups[#groups + 1] = name .. "=" .. n
    end
    table.sort(groups)
    print(split .. " cases=" .. #selected .. " " .. table.concat(groups, " "))
  else
    print(("%s matches=%d showing=%d"):format(split, #selected, math.min(#selected, limit)))
    for i = 1, math.min(#selected, limit) do
      print(selected[i])
    end
  end
end

local function ratio(x)
  return x and ("%.4f"):format(x) or "-"
end
local function engines(path)
  local run = dofile(dir .. "../report/results.lua")(path)
  print(
    ("cases=%d rounds=%d checked_processes=%d"):format(#run.ids, run.rounds, run.tests * run.rounds)
  )
  for _, key in ipairs({ "stock", "luajit" }) do
    local sum, n = 0, 0
    for _, id in ipairs(run.ids) do
      local d = run.rows[id].data
      if d[key] then
        sum = sum + math.log(d[key].warm / d.luajato.warm)
        n = n + 1
      end
    end
    if n > 0 then
      print(("LuaJato vs %s %.3fx (%d matched)"):format(key, math.exp(sum / n), n))
    end
  end
end

local function groups(rows, path)
  local totals, keys = {}, {}
  for _, r in ipairs(rows) do
    for _, k in ipairs({ "split/" .. r.split, r.id:match("^[^/]+"), (r.id:match("^[^/]+/[^/]+")) }) do
      if not totals[k] then
        totals[k] = { n = 0, sum = 0 }
        keys[#keys + 1] = k
      end
      local t = totals[k]
      t.n = t.n + 1
      t.sum = t.sum + math.log(r.speedup)
    end
  end
  table.sort(keys)
  local f <close> = assert(io.open(path, "w"))
  f:write("group\tcases\tspeedup\n")
  for _, k in ipairs(keys) do
    local t = totals[k]
    f:write(k, "\t", t.n, "\t", math.exp(t.sum / t.n), "\n")
  end
end

local function summary(path, limit, budget, mode, groupPath)
  -- Hundreds of simultaneous intervals would span all 16 pairs and settle nothing.
  local p = dofile(dir .. "../paired/stats.lua")(path, budget, mode == "confirm" and 1 or nil)
  if groupPath then
    groups(p.rows, groupPath)
  end
  local screen = mode == "quick" or mode == "full"
  local split = p.rows[1].split
  for _, r in ipairs(p.rows) do
    if r.split ~= split then
      split = "mixed"
    end
  end
  local n = p.counts
  local decision = n.regression > 0 and "regression"
    or n.uncertain > 0 and "uncertain"
    or "resolved"
  print(
    ("%s %s split=%s A=%s B=%s cpu=%s cases=%d pairs=%d A/B=%.4f"):format(
      p.a == p.b and "A/A" or "A/B",
      screen and "screen" or decision,
      split,
      p.a:sub(1, 12),
      p.b:sub(1, 12),
      p.cpu,
      #p.rows,
      p.pairs,
      p.geomean
    )
  )
  if split == "mixed" then
    local parts = {}
    for _, name in ipairs({ "train", "holdout", "evaluation" }) do
      local sum, count = 0, 0
      for _, r in ipairs(p.rows) do
        if r.split == name then
          sum, count = sum + math.log(r.speedup), count + 1
        end
      end
      if count > 0 then
        parts[#parts + 1] = ("%s=%.4f (%d)"):format(name, math.exp(sum / count), count)
      end
    end
    print("A/B " .. table.concat(parts, " ") .. ", evaluation cases not listed")
  end
  if p.rank > 0 then
    print(
      ("budget=%g%% regression=%d uncertain=%d within=%d improvement=%d"):format(
        budget,
        n.regression,
        n.uncertain,
        n.within,
        n.improvement
      )
    )
  end
  if mode == "confirm" then
    print("95% intervals for each case alone, so a few pass by chance. Check the ones you act on with compare.")
  end
  if p.rank == 0 then
    print("Descriptive only. Use compare with at least " .. p.minimum .. " pairs for intervals.")
  end
  -- Always surface supported regressions before the largest unresolved changes.
  local priority = { regression = 1, uncertain = 2, improvement = 3, within = 4 }
  if mode == "confirm" then
    priority = { regression = 1, improvement = 2, uncertain = 3, within = 4 }
  end
  table.sort(p.rows, function(a, b)
    if a.status ~= b.status then
      return priority[a.status] < priority[b.status]
    end
    local x, y = math.abs(math.log(a.speedup)), math.abs(math.log(b.speedup))
    if x == y then
      return a.id < b.id
    end
    return x > y
  end)
  if p.rank == 0 then
    print("case", "A/B", "calls")
  else
    print("case", "A/B", "low95", "high95", "AB", "BA", "status")
  end
  -- In a mixture, evaluation cases show only in the means: a name invites tuning for it.
  local shown = {}
  for _, r in ipairs(p.rows) do
    if split ~= "mixed" or r.split ~= "evaluation" then
      shown[#shown + 1] = r
    end
  end
  for i = 1, math.min(limit, #shown) do
    local r = shown[i]
    if p.rank == 0 then
      print(r.id, ratio(r.speedup), r.calls)
    else
      print(r.id, ratio(r.speedup), ratio(r.low), ratio(r.high), ratio(r.ab), ratio(r.ba), r.status)
    end
  end
  if screen then
    return 0
  end
  if n.regression > 0 then
    return 1
  end
  if n.uncertain > 0 then
    return 3
  end
  return 0
end
local ok, code = pcall(function()
  if arg[1] == "summary" then
    return summary(arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5], arg[6])
  elseif arg[1] == "engines" then
    return engines(arg[2])
  elseif arg[1] == "hot" then
    arg = { [0] = "diversity/find.lua", "diversity/index.tsv", arg[4], arg[2], arg[3], compact = true }
    dofile("diversity/find.lua")
    return
  end
  discover(arg[1], arg[2], tonumber(arg[3]), arg[4])
end)
if not ok then
  io.stderr:write(tostring(code):gsub("^.-:%d+: ", "") .. "\n")
  os.exit(2)
end
os.exit(code or 0)
