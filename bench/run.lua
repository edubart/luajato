-- Use run.sh from any directory, or lua5.5 run.lua here.
local usage = [[
run.sh metrics --baseline TIME.tsv --output NEW.tsv [options] (see metrics --help)
run.sh list|check|train|time|probe|diagnose [options]
  --match PATTERN    Lua pattern on category/area/name (repeat for a union)
  --split SET        train, holdout, evaluation or all (train restricts to train)
  --engines NAMES    comma-separated qlua,stock,luajit,pgo,off,tier1
  --qlua PATH        QLua for qlua, off and tier1 (default qlua)
  --pgo PATH         optional PGO QLua executable, select with --engines
  --stock PATH       stock interpreter (default .build/lua-stock or lua5.5)
  --luajit PATH      LuaJIT (default luajit)
  --jobs N           concurrent cases (time defaults to 1, otherwise 6)
  --cpus IDS         pin each worker to a CPU, e.g. 2,4,6,12
  --rounds N         fresh processes per engine for time (5)
  --ms N             target batch time in milliseconds (20)
  --batches N        consecutive measured batches per process (7, minimum 3)
  --calls N          exact calls per batch, bypass calibration for threshold studies
  --repeat N         checks per process in check or train (check 2, train 8 on/1 off)
  --input PROFILE    fixed, sorted, reverse, runs or shuffle (last four select sorts)
  --data N           data seed for shuffle/runs (default 1729)
  --threshold N      override QLua JIT thresholds (including 0)
  --notes FILE       add plain-text build notes to time run metadata
  --replay TSV       diagnose uses round one's QLua invocation counts from this time run
  --stats PATH       optional QLua -DLUAJ_STATS executable for diagnose compiler costs
  --seed N           seed for case order (42)
  --timeout N        seconds per child (60)
  --output FILE      time results (default last.tsv in suite directory)
]]
local mode = arg[1]
if not mode or mode == "--help" then
  print(usage)
  os.exit(mode ~= nil)
end
assert(
  ({ list = true, probe = true, diagnose = true, check = true, train = true, time = true })[mode],
  usage
)
local patterns = {}
local opts = {
  input = "fixed",
  data = 1729,
  batches = 7,
  calls = 0,
  ["repeat"] = 0,
  stats = "",
  threshold = "",
  notes = "",
  replay = "",
  match = "",
  split = mode == "train" and "train" or "all",
  engines = mode == "train" and "qlua,off" or mode == "diagnose" and "qlua" or "qlua,stock,luajit",
  qlua = "",
  pgo = "",
  stock = "",
  luajit = "",
  jobs = 0,
  cpus = "",
  rounds = 5,
  ms = 20,
  seed = 42,
  timeout = 60,
  output = "",
}
for i = 2, #arg, 2 do
  local key = arg[i]:match("^%-%-(%w+)$")
  local value = arg[i + 1]
  assert(opts[key] ~= nil and value, "invalid option " .. arg[i])
  if type(opts[key]) == "number" then
    value = math.tointeger(value)
    assert(value and value > 0, "positive integer required for " .. key)
  end
  if key == "match" then
    patterns[#patterns + 1] = value
  else
    opts[key] = value
  end
end
assert(opts.data <= 2147483646, "data seed must be in 1..2147483646")
assert(opts.batches >= 3, "need at least three batches")
assert(
  opts.threshold == "" or (opts.threshold:match("^%d+$") and tonumber(opts.threshold) < 2147483648),
  "bad threshold"
)
assert(mode ~= "diagnose" or opts.threshold == "", "diagnose inherits thresholds from the replay")
assert(opts.notes == "" or mode == "time", "--notes is for timing")
assert(opts.calls == 0 or mode == "time", "--calls is for time")
assert(opts["repeat"] == 0 or mode == "train" or mode == "check", "--repeat is for train or check")
assert(
  (mode == "diagnose") == (opts.replay ~= ""),
  "diagnose requires --replay, reserved for that mode"
)
assert(mode == "diagnose" or opts.stats == "", "--stats is for diagnose")
assert(mode ~= "diagnose" or opts.engines == "qlua", "diagnose uses only qlua")
assert(
  ({ fixed = true, sorted = true, reverse = true, runs = true, shuffle = true })[opts.input],
  "bad input profile"
)
local function matches(id)
  for _, pattern in ipairs(patterns) do
    if id:match(pattern) then
      return true
    end
  end
  return #patterns == 0
end
assert(mode ~= "train" or opts.split == "train", "cannot profile the holdout or evaluation set")
assert(
  opts.split == "all"
    or opts.split == "holdout"
    or opts.split == "train"
    or opts.split == "evaluation",
  "invalid split"
)
assert(mode ~= "check" or opts["repeat"] ~= 1, "check requires at least two invocations")
local function quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end
local function path(s, default)
  if s == "" then
    return default
  end
  if s:sub(1, 1) == "/" then
    return s
  end
  return (os.getenv("BENCH_CALLER") or ".") .. "/" .. s
end
local function command(cmd)
  local pipe = assert(io.popen(cmd .. " 2>&1"))
  local text = pipe:read("a")
  assert(pipe:close(), cmd .. " failed: " .. text)
  return (text:gsub("%s+$", ""))
end
local function list(s)
  local t = {}
  for word in s:gmatch("[^,]+") do
    t[#t + 1] = word
  end
  assert(table.concat(t, ",") == s, "malformed list")
  return t
end
local cpus = list(opts.cpus)
local used = {}
for _, cpu in ipairs(cpus) do
  assert(cpu:match("^%d+$") and not used[tonumber(cpu)], "invalid or repeated CPU")
  used[tonumber(cpu)] = true
  command("taskset -c " .. cpu .. " true")
end
assert(#cpus == 0 or opts.jobs == 0 or opts.jobs == #cpus, "use one job per CPU")
local jobs = #cpus > 0 and #cpus or opts.jobs > 0 and opts.jobs or mode == "time" and 1 or 6
local function fingerprint()
  return command(
    "find cases catalog.lua worker.lua expected.lua -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum"
  ):match("^%x+")
end
local replay
if mode == "diagnose" then
  replay = dofile("report/results.lua")(path(opts.replay))
  assert(replay.suite == fingerprint(), "workload fingerprint changed since timing")
  opts.input, opts.data, opts.batches = replay.input, replay.data, replay.batches
  opts.calls = replay.calls
  opts.ms = assert(tonumber(replay.raw:match("\n# rounds=%d+ ms=(%d+)")))
  opts.threshold = replay.raw:match("\n# threshold (%d+)\n") or ""
  assert(opts.batches >= 3, "diagnose requires a multi-batch run")
end
local cases, selected = dofile("catalog.lua"), {}
local expected = mode ~= "probe" and mode ~= "list" and dofile("expected.lua")
local known = {}
for _, c in ipairs(cases) do
  known[c.id] = true
  if expected then
    assert(type(expected[c.id]) == "string" and #expected[c.id] > 0, "no oracle for " .. c.id)
  end
  if
    (not replay or replay.rows[c.id])
    and (opts.input == "fixed" or c.inputs)
    and matches(c.id)
    and (opts.split == "all" or c.split == opts.split)
  then
    selected[#selected + 1] = c
    if mode == "list" then
      print(c.id, c.split, c.modern and "55" or c.bits and "bits" or "all", c.file)
    end
  end
end
if expected then
  for id in pairs(expected) do
    assert(known[id], "orphan oracle " .. id)
  end
end
assert(#selected > 0, "no matching cases")
if mode == "list" then
  io.stderr:write(#selected, " cases\n")
  return
end
local stock = io.open(".build/lua-stock")
local bin = {
  pgo = path(opts.pgo, "qlua-pgo"),
  qlua = path(opts.qlua, "qlua"),
  stock = path(opts.stock, stock and ".build/lua-stock" or "lua5.5"),
  luajit = path(opts.luajit, "luajit"),
}
if stock then
  stock:close()
end
bin.off, bin.tier1 = bin.qlua, bin.qlua
local engines = list(mode == "probe" and "stock" or opts.engines)
assert(#engines > 0, "select at least one engine")
local meta, hash = {}, {}
for _, e in ipairs(engines) do
  assert(bin[e] and not hash[e], "invalid or duplicate engine " .. e)
  local exe = quote(bin[e])
  local ver = command('env -i PATH="$PATH" ' .. exe .. " -v")
  assert(ver:match(e == "luajit" and "^LuaJIT 2%." or "^Lua 5%.5"), "unexpected version: " .. ver)
  if e ~= "luajit" then
    -- Both QLua and PUC Lua print Lua 5.5 in their banners.
    local probe = command('env -i PATH="$PATH" LUA_JIT_STATS=1 ' .. exe .. " -e ''")
    if e == "stock" then
      assert(probe == "", "expected stock Lua, got JIT or diagnostic output")
    else
      assert(
        probe:match("^%[jit%] tier2: candidates") and not probe:find("[jit] cost:", 1, true),
        "expected a QLua release build with JIT enabled for " .. e
      )
    end
  end
  hash[e] = command('sha256sum -- "$(command -v ' .. exe .. ')"'):match("^%x+")
  assert(hash[e], "missing executable " .. bin[e])
  meta[#meta + 1] = e .. " " .. ver .. " " .. hash[e]
end
assert(
  not hash.stock
    or (
      hash.stock ~= hash.qlua
      and hash.stock ~= hash.off
      and hash.stock ~= hash.tier1
      and hash.stock ~= hash.pgo
    ),
  "identical stock and QLua binaries"
)
assert(
  not hash.pgo or (hash.pgo ~= hash.qlua and hash.pgo ~= hash.off and hash.pgo ~= hash.tier1),
  "identical PGO and QLua binaries"
)
if hash.luajit then
  local syntax = command(
    'env -i PATH="$PATH" '
      .. quote(bin.luajit)
      .. " -e "
      .. quote(
        [[assert(jit.status(),"LuaJIT disabled") print(loadstring("return (3 & 1) ~ (8 >> 1)") and "yes" or "no")]]
      )
  )
  assert(syntax == "yes" or syntax == "no", "unexpected LuaJIT probe")
  for _, c in ipairs(selected) do
    if c.bits then
      c.modern = syntax == "no"
    end
  end
  meta[#meta + 1] = "LuaJIT bit operator syntax " .. syntax
end
if replay then
  assert(replay.raw:find("# " .. meta[1] .. "\n", 1, true), "different QLua executable")
end
local diagnostics = dofile("runner/diagnostics.lua")
if opts.threshold ~= "" then
  meta[#meta + 1] = "threshold " .. opts.threshold
end
if opts.notes ~= "" then
  for line in io.lines(path(opts.notes)) do
    assert(not line:find("[<%c]"), "notes must use plain text")
    meta[#meta + 1] = "note " .. line
  end
end
local out
local rss = mode == "diagnose" and io.open("/usr/bin/time", "r")
if rss then
  rss:close()
end
if mode == "time" or mode == "diagnose" then
  local output = path(opts.output, replay and "diagnostics.tsv" or "last.tsv")
  local source = replay and path(opts.replay)
  if replay then
    assert(
      command("realpath -m -- " .. quote(output)) ~= command("realpath -- " .. quote(source)),
      "cannot overwrite replay input"
    )
  end
  out = assert(io.open(output, "w"))
  out:write(
    "# ",
    os.date("!%Y-%m-%dT%H:%M:%SZ"),
    " ",
    command("uname -sm"),
    " ",
    command([[awk -F ': ' '/^model name/{print $2; exit}' /proc/cpuinfo]]),
    "\n"
  )
  out:write(
    "# rounds=",
    replay and 1 or opts.rounds,
    " ms=",
    opts.ms,
    " seed=",
    opts.seed,
    " jobs=",
    jobs,
    " cpus=",
    opts.cpus,
    " engines=",
    opts.engines,
    " cases=",
    #selected,
    "\n"
  )
  out:write("# suite ", fingerprint(), "\n")
  out:write(
    "# driver ",
    command("sha256sum run.lua run.sh runner/*.lua | sha256sum"):match("^%x+"),
    "\n"
  )
  out:write(
    "# protocol=2 batches=",
    opts.batches,
    " calls=",
    opts.calls,
    " input=",
    opts.input,
    " data=",
    opts.data,
    "\n"
  )
  if replay then
    out:write("# replay ", command("sha256sum < " .. quote(source)):match("^%x+"), "\n")
    if opts.stats ~= "" then
      out:write("# stats ", command("sha256sum < " .. quote(path(opts.stats))):match("^%x+"), "\n")
      out:write("# stats_clock process-cpu\n")
    end
  end
  for _, line in ipairs(meta) do
    out:write("# ", line, "\n")
  end
  out:write(
    replay and diagnostics.header
      or "case\tsplit\tcompat\tcpu\tengine\tround\tfirst_us\twarmup_calls\titerations\tbatches_us",
    "\n"
  )
end

local passed, failed, skipped = 0, 0, 0
local answers = {}
local function measure(c, e, cpu, r)
  local spec = replay and replay.rows[c.id].data.qlua.schedule
  local function execute(kind)
    local env = e == "off" and "LUA_JIT=0"
      or e == "tier1" and "LUA_JIT_TIER=1"
      or kind == "trace" and "LUA_JIT_STATS=1"
      or ""
    if opts.threshold ~= "" and e ~= "stock" and e ~= "luajit" then
      env = env .. " LUA_JIT_THRESHOLD=" .. opts.threshold
    end
    local script = (mode == "check" or mode == "train") and "runner/check.lua" or "worker.lua"
    local cmd = ('env -i PATH="$PATH" LC_ALL=C TZ=UTC %s timeout -k 2 %d %s %s %s %s '):format(
      env,
      opts.timeout,
      cpu and "taskset -c " .. cpu or "",
      kind == "trace" and rss and "/usr/bin/time -f 'rss %M'" or "",
      quote(kind == "cost" and path(opts.stats) or bin[e]),
      script
    )
    local count = opts["repeat"] > 0 and opts["repeat"]
      or mode == "check" and 2
      or e == "off" and 1
      or 8
    for _, v in ipairs({
      c.file,
      c.name,
      c.kind,
      c.size,
      mode,
      opts.ms,
      expected and expected[c.id] or "",
      count,
      opts.batches,
      spec and spec.n or opts.calls,
      opts.input,
      opts.data,
      spec and spec.warmup,
    }) do
      cmd = cmd .. quote(v) .. " "
    end
    local pipe = assert(io.popen(cmd .. " </dev/null 2>&1"))
    coroutine.yield()
    local text = pipe:read("a")
    local ok, why, status = pipe:close()
    if not ok then
      text = ("%s %s "):format(why, status) .. text
    end
    return ok, text
  end
  local ok, text
  if replay then
    local row, err = diagnostics.collect(execute, opts.stats ~= "")
    if row then
      out:write(c.id, "\t", 1 + spec.warmup + spec.n * opts.batches, "\t", row, "\n")
      return true
    end
    text = err
  else
    ok, text = execute()
  end
  if ok then
    if mode == "probe" and #text > 0 then
      answers[c.id] = text
      return true
    end
    if mode == "time" then
      local cold, warmup, n, t = text:match("^(%d+) (%d+) (%d+) ([%d,]+)\n$")
      if t and #list(t) == opts.batches and tonumber(n) > 0 then
        out:write(
          table.concat(
            { c.id, c.split, c.modern and "55" or "all", cpu or "-", e, r, cold, warmup, n, t },
            "\t"
          ),
          "\n"
        )
        return true
      end
    elseif text == "checked\n" and (mode == "check" or mode == "train") then
      return true
    end
  end
  io.stderr:write(("FAIL %s %s round %d %s\n"):format(c.id, e, r, text:sub(1, 1800)))
  return false
end
math.randomseed(opts.seed, 0)
for i = #selected, 2, -1 do
  local j = math.random(i)
  selected[i], selected[j] = selected[j], selected[i]
end
local nextcase = 0
local function worker(cpu)
  while nextcase < #selected do
    nextcase = nextcase + 1
    local index = nextcase
    local c = selected[index]
    local order, bad = {}, {}
    for _, e in ipairs(engines) do
      if c.modern and e == "luajit" then
        skipped = skipped + 1
      else
        order[#order + 1] = e
      end
    end
    for r = 1, mode == "time" and opts.rounds or 1 do
      for j = 1, #order do
        local e = order[1 + (index + r + j - 3) % #order]
        if not bad[e] and not measure(c, e, cpu, r) then
          bad[e] = true
        end
      end
    end
    for _, e in ipairs(order) do
      if bad[e] then
        failed = failed + 1
      else
        passed = passed + 1
      end
    end
  end
end
local slots = {}
for i = 1, math.min(jobs, #selected) do
  slots[i] = coroutine.create(worker)
end
repeat
  local busy = false
  for i, co in ipairs(slots) do
    if coroutine.status(co) ~= "dead" then
      local ok, msg = coroutine.resume(co, cpus[i])
      assert(ok, msg)
      busy = true
    end
  end
until not busy
if mode == "probe" then
  for _, c in ipairs(cases) do
    if answers[c.id] then
      print((("  [%q] = %q,"):format(c.id, answers[c.id]):gsub("\\\n", "\\n")))
    end
  end
end
if out then
  out:write("# passed=", passed, " failed=", failed, " skipped=", skipped, "\n")
  assert(out:close())
end
io.stderr:write(
  ("%d cases, %d passed, %d failed, %d incompatible engine/case pairs\n"):format(
    #selected,
    passed,
    failed,
    skipped
  )
)
os.exit(failed == 0 and passed > 0)
