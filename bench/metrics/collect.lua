-- Controller for the equal-call metrics track. The primary timing data
-- identifies matching binaries and supplies a frozen schedule for all builds.
local stage = arg[1]
if stage == "--help" then
  print([[metrics/run.sh --baseline TIME.tsv --output NEW.tsv [options]
  --cpus LIST        pin one worker per CPU (default first allowed CPU)
  --rounds N         fresh processes per case and engine (default 3)
  --calls N          measured calls after 1+N warmup calls (default automatic)
  --schedule FILE    reuse calls from a previous metrics TSV on a new build
  --match PATTERN    select case IDs by Lua pattern, repeat for a union
  --engines LIST     subset of the timing engines (default all)
  --backend MODE     auto (perf → hyperfine → cpu), perf (require all events),
                     hyperfine (whole process), cpu (CPU time and RSS)
  --timeout N        seconds per process, default 90
Executables use --qlua, --stock, --luajit, --pgo or the corresponding
QLUA, STOCK, LUAJIT and PGO environment variables.
Paths for data files are relative to the caller. No existing output is overwritten.]])
  return
end
local root = assert(os.getenv("METRIC_TMP")) .. "/"
local core = stage == "collect" and arg[2]
local events = dofile("metrics/events.lua")
local function read(p)
  local f <close> = assert(io.open(p))
  return f:read("a")
end
local function write(p, s)
  local f <close> = assert(io.open(p, "w"))
  assert(f:write(s))
end
local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end
local function exec(cmd)
  local p = assert(io.popen(cmd .. " 2>&1"))
  local out = p:read("a")
  local ok, why, code = p:close()
  return ok, out, why, code
end
local function command(cmd)
  local ok, out, why, code = exec(cmd)
  if not ok then
    error(("%s %s %s"):format(why, code, out:sub(1, 900)))
  end
  return (out:gsub("%s+$", ""))
end
local function path(s)
  return s:sub(1, 1) == "/" and s or os.getenv("BENCH_CALLER") .. "/" .. s
end
local function split(s)
  local a, used = {}, {}
  for v in s:gmatch("[^,]+") do
    assert(not used[v], "duplicate item " .. v)
    used[v] = true
    a[#a + 1] = v
  end
  assert(#a > 0 and table.concat(a, ",") == s, "malformed list")
  return a
end
local opts = {
  cpus = "",
  baseline = "",
  output = "",
  backend = "auto",
  rounds = 3,
  timeout = 90,
  calls = 0,
  engines = "",
  match = "",
  schedule = "",
  qlua = "",
  stock = "",
  luajit = "",
  pgo = "",
}
local patterns = {}
for i = core and 3 or 2, #arg, 2 do
  local key, v = arg[i]:match("^%-%-(%w+)$"), arg[i + 1]
  assert(opts[key] and v, "invalid option " .. arg[i])
  if type(opts[key]) == "number" then
    v = math.tointeger(v)
    assert(v and v > 0, "expected positive integer")
  end
  if key == "match" then
    patterns[#patterns + 1] = v
  else
    opts[key] = v
  end
end
assert(opts.baseline ~= "" and opts.output ~= "", "need --baseline and --output")
assert(
  ({ auto = true, perf = true, hyperfine = true, cpu = true })[opts.backend],
  "invalid backend"
)
local baseline, output = path(opts.baseline), path(opts.output)
local source = dofile("report/results.lua")(baseline)
assert(source.suite and source.batches >= 3, "expected a current baseline")
local threshold = source.raw:match("\n# threshold (%d+)\n")
local configuration = ("# input=%s data=%d threshold=%s"):format(
  source.input,
  source.data,
  threshold or "default"
)
local previous
if opts.schedule ~= "" then
  assert(opts.calls == 0, "choose --calls or --schedule")
  previous = dofile("metrics/results.lua").load(path(opts.schedule))
  assert(
    previous.suite == source.suite and previous.configuration == configuration,
    "incompatible metrics schedule"
  )
end
local engines =
  split(opts.engines ~= "" and opts.engines or source.raw:match("\n# rounds=[^\n]- engines=(%S+)"))
local cpus = split(
  opts.cpus ~= "" and opts.cpus
    or assert(read("/proc/self/status"):match("Cpus_allowed_list:%s*(%d+)"))
)
local bins = {}
local default = {
  stock = io.open(".build/lua-stock") and ".build/lua-stock" or "lua5.5",
  qlua = "qlua",
  luajit = "luajit",
  pgo = "qlua-pgo",
}
local function hash(cmd)
  return assert(command(cmd):match("^%x+"))
end
local function metadata()
  local suite = hash(
    "find cases catalog.lua worker.lua expected.lua -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum"
  )
  assert(suite == source.suite, "primary workload fingerprint changed")
  local meta = {
    configuration,
    "# schedule "
      .. (previous and hash("sha256sum < " .. quote(path(opts.schedule))) or "automatic"),
    "# baseline " .. hash("sha256sum < " .. quote(baseline)),
    "# suite " .. suite,
    "# driver "
      .. hash(
        "sha256sum metrics/run.sh metrics/collect.lua metrics/events.lua metrics/worker.lua metrics/probe.lua metrics/hyperfine.lua | sha256sum"
      ),
  }
  for _, e in ipairs(engines) do
    assert(source.engines[e], "missing engine in reference: " .. e)
    local key = (e == "off" or e == "tier1") and "qlua" or e
    local exe = opts[key] ~= "" and opts[key] or os.getenv(key:upper()) or default[key]
    if (opts[key] ~= "" or os.getenv(key:upper())) and exe:find("/", 1, true) then
      exe = path(exe)
    end
    local bin = command("command -v " .. quote(exe))
    local digest = hash("sha256sum < " .. quote(bin))
    assert(digest == source.raw:match("\n# " .. e .. " [^\n]+ (%x+)\n"), "binary mismatch: " .. e)
    bins[e] = quote(bin)
    meta[#meta + 1] = "# " .. e .. " " .. digest
  end
  return table.concat(meta, "\n") .. "\n"
end
local signature = metadata()
local cases = {}
local function matches(id)
  for _, p in ipairs(patterns) do
    if id:match(p) then
      return true
    end
  end
  return #patterns == 0
end
for _, c in ipairs(dofile("catalog.lua")) do
  local row = source.rows[c.id]
  if row and matches(c.id) then
    c.order = {}
    for _, e in ipairs(engines) do
      if row.data[e] then
        table.insert(c.order, e)
      end
    end
    if #c.order > 0 then
      local count = row.data.qlua.schedule.n
      if row.data.stock and source.calls == 0 then
        count = math.min(count, math.ceil(0.060 / row.data.stock.warm))
      end
      c.calls = opts.calls > 0 and opts.calls or count
      if previous then
        c.calls = assert(previous.rows[c.id], "missing schedule for " .. c.id).calls
      end
      cases[#cases + 1] = c
    end
  end
end
assert(#cases > 0, "no matched cases")
local function perf(dir)
  return "perf stat -D -1 --control=fifo:"
    .. dir
    .. "/ctl,"
    .. dir
    .. "/ack -o "
    .. dir
    .. "/perf -x ';' --no-big-num -e "
    .. events.spec
    .. " -- "
end
local function prefix(cpu)
  return 'env -i PATH="$PATH" LC_ALL=C TZ=UTC timeout -k 2 '
    .. opts.timeout
    .. " taskset -c "
    .. cpu
    .. " "
end
local hyper = dofile("metrics/hyperfine.lua")
local function hyperfine(cpu, d, env, cmd)
  local hf = prefix(cpu)
    .. "env "
    .. env
    .. "hyperfine -N --runs 1 --style none --metrics all --export-json "
    .. d
    .. "/hf.json --output "
    .. d
    .. "/hf.out "
    .. quote(cmd)
    .. " </dev/null"
  local ok, err = exec(hf)
  assert(ok, err ~= "" and err or "Hyperfine command failed")
  local data, num = hyper.parse(read(d .. "/hf.json"))
  return read(d .. "/hf.out"), data, num
end
if stage == "plan" then
  assert(not io.open(output), "choose a new output file")
  local enabled = opts.backend == "perf" or opts.backend == "auto"
  for _, cpu in ipairs(cpus) do
    assert(cpu:match("^%d+$") and tostring(tonumber(cpu)) == cpu, "bad CPU")
    local d = root .. cpu
    command("taskset -c " .. cpu .. " true && mkdir " .. d)
    if enabled then
      command("mkfifo " .. d .. "/ctl " .. d .. "/ack")
      local probe = prefix(cpu)
        .. perf(d)
        .. quote(os.getenv("LUA55") or "lua5.5")
        .. " metrics/probe.lua "
        .. d
      local ok, out = exec(probe)
      local num = 0
      if ok then
        local parsed, err, n = pcall(events.parse, read(d .. "/perf"))
        if parsed then
          num = n
        else
          out = err
        end
      end
      if opts.backend == "perf" then
        assert(num == #events.names, "all perf counters required on CPU " .. cpu .. ": " .. out)
      end
      if num == 0 then
        io.stderr:write(
          "No usable perf counters on CPU ",
          cpu,
          ". Trying Hyperfine. ",
          out:sub(1, 300),
          "\n"
        )
        enabled = false
      elseif num < #events.names then
        io.stderr:write("Only ", num, " events available on CPU ", cpu, "\n")
      end
    end
  end
  local backend = enabled and "perf" or "cpu"
  if not enabled and opts.backend ~= "cpu" then
    backend = "hyperfine"
    for _, cpu in ipairs(cpus) do
      local ok, out, _, num = pcall(
        hyperfine,
        cpu,
        root .. cpu,
        "",
        quote(os.getenv("LUA55") or "lua5.5") .. " -e " .. quote("print(17)")
      )
      if not ok or out ~= "17\n" then
        assert(opts.backend ~= "hyperfine", "Hyperfine 2 probe failed: " .. tostring(out))
        io.stderr:write(
          "Hyperfine 2 probe failed. Collecting CPU and RSS only. ",
          tostring(out):sub(1, 300),
          "\n"
        )
        backend = "cpu"
        break
      elseif num == 0 then
        io.stderr:write(
          "Hyperfine returned no usable counters on CPU ",
          cpu,
          ". Process CPU and RSS are still available.\n"
        )
      end
    end
  end
  write(root .. "backend", backend)
  write(root .. "cpus", table.concat(cpus, "\n") .. "\n")
  write(root .. "signature", signature)
  write(
    root .. "date",
    os.date("!%FT%TZ")
      .. " "
      .. command("uname -smr")
      .. " "
      .. command([[awk -F ': ' '/^model name/{print $2; exit}' /proc/cpuinfo]])
  )
  io.stderr:write(
    #cases,
    " cases, ",
    opts.rounds,
    opts.rounds == 1 and " round, " or " rounds, ",
    read(root .. "backend"),
    ", CPUs ",
    table.concat(cpus, ","),
    "\n"
  )
  return
end
assert(signature == read(root .. "signature"), "workloads or executables changed")
local backend = read(root .. "backend")
local enabled = backend == "perf"
if core then
  local dir = root .. core
  local out <close> = assert(io.open(dir .. "/rows", "w"))
  local answers = dofile("expected.lua")
  for i, c in ipairs(cases) do
    if cpus[(i - 1) % #cpus + 1] == core then
      local args = {}
      for j, v in ipairs({
        enabled and dir or "-",
        tostring(c.calls),
        source.input,
        tostring(source.data),
        c.file,
        c.name,
        c.kind,
        c.size,
        answers[c.id],
      }) do
        args[j] = quote(v)
      end
      for r = 1, opts.rounds do
        for j = 1, #c.order do
          local e = c.order[1 + (i + r + j - 3) % #c.order]
          local env = e == "tier1" and "LUA_JIT_TIER=1 " or e == "off" and "LUA_JIT=0 " or ""
          if threshold and e ~= "stock" and e ~= "luajit" then
            env = env .. "LUA_JIT_THRESHOLD=" .. threshold .. " "
          end
          local child = bins[e] .. " metrics/worker.lua " .. table.concat(args, " ")
          local ok, text, data, n
          if backend == "hyperfine" then
            ok, text, data, n = pcall(hyperfine, core, dir, env, child)
            assert(ok, c.id .. " " .. e .. " failed: " .. tostring(text))
          else
            local cmd = prefix(core)
              .. (enabled and perf(dir) or "")
              .. "env "
              .. env
              .. child
              .. " </dev/null"
            ok, text = exec(cmd)
            data, n = events.parse(enabled and read(dir .. "/perf") or "")
          end
          local cleaned = text:gsub("Events disabled\n", ""):gsub("Events enabled\n", "")
          local us, rss = cleaned:match("^measured (%d+) ([%d%-]+)\n$")
          assert(ok and us, c.id .. " " .. e .. " failed: " .. text:sub(1, 800))
          assert(
            opts.backend ~= "perf" or n == #events.names,
            "counter unavailable: " .. c.id .. " " .. e
          )
          out:write(table.concat({ c.id, e, r, core, c.calls, us, rss, data }, "\t"), "\n")
        end
      end
      out:flush()
    end
  end
  return
end
assert(stage == "publish")
local n = 0
for _, c in ipairs(cases) do
  n = n + #c.order * opts.rounds
end
local body = {}
for _, cpu in ipairs(cpus) do
  body[#body + 1] = read(root .. cpu .. "/rows")
end
local rows = table.concat(body)
local _, actual = rows:gsub("\n", "")
assert(n == actual, "incomplete metrics run")
local head = ("# %s\n# metrics=1 backend=%s rounds=%d cases=%d engines=%s cpus=%s calls=%d\n"):format(
  read(root .. "date"),
  read(root .. "backend"),
  opts.rounds,
  #cases,
  table.concat(engines, ","),
  table.concat(cpus, ","),
  opts.calls
)
if enabled then
  head = head .. "# " .. command("perf version") .. "\n"
elseif backend == "hyperfine" then
  head = head .. "# " .. command("hyperfine --version") .. "\n"
end
local result = head
  .. signature
  .. (backend == "hyperfine" and events.columns .. "\tprocess_cpu_us\tprocess_peak_kib" or events.columns)
  .. "\n"
  .. rows
  .. "# passed="
  .. n
  .. " failed=0\n"
write(root .. "complete", result)
dofile("metrics/results.lua").load(
  root .. "complete",
  source,
  hash("sha256sum < " .. quote(baseline))
)
command("set -C; cat " .. root .. "complete >" .. quote(output))
io.stderr:write(n, " verified measurements\n")
