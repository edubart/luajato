-- Equal-work, fresh-process pairs. The main worker owns the checks and clock.
local usage = [[
paired/run.sh --a PATH --b PATH --cpu LIST --output FILE [options]
  --cpu LIST        one worker per CPU, decimal IDs separated by commas
  --pairs N         randomized fresh process pairs per workload (21)
  --ms N            baseline pilot target ms per batch (5)
  --calls N         fix calls per batch instead of a pilot
  --batches N       batches per process (5, at least 3)
  --split SET       all (default), train, holdout, evaluation
  --match PATTERN   Lua pattern on case ID, repeat for a union
  --seed N          order seed (42)
  --timeout N       seconds allowed per process (60)
Paths are relative to the invoking directory. Output must be a new file.
]]
if not arg[1] or arg[1] == "--help" then
  print(usage)
  os.exit(arg[1] ~= nil)
end
local opts = {
  a = "",
  b = "",
  cpu = "",
  output = "",
  pairs = 21,
  ms = 5,
  calls = 0,
  batches = 5,
  split = "all",
  match = "",
  seed = 42,
  timeout = 60,
}
local patterns, provided = {}, {}
for i = 1, #arg, 2 do
  local key, value = arg[i]:match("^%-%-(%w+)$"), arg[i + 1]
  assert(opts[key] and value and #value > 0, "invalid argument " .. arg[i])
  if key == "match" then
    patterns[#patterns + 1] = value
  else
    assert(not provided[key], "duplicate option --" .. key)
    provided[key] = true
    if type(opts[key]) == "number" then
      value = math.tointeger(value)
      assert(value and value > 0, "positive integer required for --" .. key)
    end
    opts[key] = value
  end
end
for _, key in ipairs({ "a", "b", "cpu", "output" }) do
  assert(provided[key], "missing --" .. key)
end
assert(not (provided.ms and provided.calls), "choose --ms or --calls")
assert(opts.batches >= 3 and opts.batches <= 10000, "need 3..10000 batches")
assert(opts.pairs <= 1000, "maximum 1000 pairs")
assert(
  ({ train = true, holdout = true, evaluation = true, all = true })[opts.split],
  "invalid split"
)
local function quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end
local function path(value)
  if value:sub(1, 1) == "/" then
    return value
  end
  return (os.getenv("BENCH_CALLER") or ".") .. "/" .. value
end
local function readpipe(pipe, context)
  local text = pipe:read("a")
  local ok, why, status = pipe:close()
  if not ok then
    error(("%s (%s %s) %s"):format(context, why, status, text:sub(1, 1500)))
  end
  return text
end
local function command(s)
  return (readpipe(assert(io.popen(s .. " 2>&1")), s):gsub("%s+$", ""))
end
local cpus, used = {}, {}
for cpu in opts.cpu:gmatch("[^,]+") do
  assert(
    cpu:match("^%d+$") and tostring(tonumber(cpu)) == cpu and not used[cpu],
    "bad or repeated CPU"
  )
  used[cpu] = true
  command("taskset -c " .. cpu .. " true")
  cpus[#cpus + 1] = cpu
end
assert(table.concat(cpus, ",") == opts.cpu, "malformed CPU list")
local function matches(id)
  for _, p in ipairs(patterns) do
    if id:match(p) then
      return true
    end
  end
  return #patterns == 0
end
local cases, expected = {}, dofile("expected.lua")
for _, c in ipairs(dofile("catalog.lua")) do
  if (opts.split == "all" or c.split == opts.split) and matches(c.id) then
    assert(type(expected[c.id]) == "string" and #expected[c.id] > 0, "missing oracle " .. c.id)
    cases[#cases + 1] = c
  end
end
assert(#cases > 0, "no matching cases")
local env = 'env -i PATH="$PATH" LC_ALL=C TZ=UTC timeout -k 2 ' .. opts.timeout .. " "
-- Both processes of a pair get the same hash seed, and the CPU's frequency is
-- taken out of their clock (probe/shim.c). Another pair gets another seed.
local prefix = assert(os.getenv("BENCH_PREFIX"), "start this with paired/run.sh")
local binaries = { A = quote(path(opts.a)), B = quote(path(opts.b)) }
for _, exe in ipairs({ binaries.A, binaries.B }) do
  local ver = command(env .. exe .. " -v")
  local probe = command(env .. "env LUA_JIT_STATS=1 " .. exe .. " -e ''")
  assert(
    ver:match("^Lua 5%.5")
      and probe:match("^%[jit%] tier2: candidates")
      and not probe:find("[jit] cost:", 1, true),
    "expected a LuaJato release build"
  )
end
local function signature()
  local function hash(cmd)
    local result = command(cmd):match("^%x+")
    assert(result and #result == 64, "hash failed for " .. cmd)
    return result
  end
  return table.concat({
    "# a " .. hash("sha256sum < " .. binaries.A),
    "# b " .. hash("sha256sum < " .. binaries.B),
    "# suite "
      .. hash(
        "find cases catalog.lua worker.lua expected.lua -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum"
      ),
    "# driver " .. hash("sha256sum paired/run.lua paired/run.sh probe/shim.c | sha256sum"),
  }, "\n")
end
local sig = signature()
local output = path(opts.output)
command("set -C; : > " .. quote(output))
local out <close> = assert(io.open(output, "w"))
out:write(
  "# paired=1 cases=",
  #cases,
  " pairs=",
  opts.pairs,
  " batches=",
  opts.batches,
  " calls=",
  opts.calls,
  " ms=",
  opts.calls == 0 and opts.ms or 0,
  " seed=",
  opts.seed,
  " cpu=",
  opts.cpu,
  "\n",
  sig,
  "\n# host ",
  command("uname -smr"),
  " ",
  command([[awk -F ': ' '/^model name/{print $2; exit}' /proc/cpuinfo]]),
  "\n# utc ",
  os.date("!%Y-%m-%dT%H:%M:%SZ"),
  "\n"
)
local function shuffle(items)
  for i = #items, 2, -1 do
    local j = math.random(i)
    items[i], items[j] = items[j], items[i]
  end
end
-- Assign CPUs once. Precompute the complete design before seeing timings.
math.randomseed(opts.seed, 0)
shuffle(cases)
for i, c in ipairs(cases) do
  c.cpu = cpus[1 + (i - 1) % #cpus]
  c.calls = opts.calls
end
local design = {}
for pair = 1, opts.pairs do
  local list = {}
  for i, c in ipairs(cases) do
    list[i] = { case = c, order = math.random(2) == 1 and "AB" or "BA" }
  end
  shuffle(list)
  design[pair] = list
end
local function measure(c, e, pair)
  local cmd = env .. "taskset -c " .. c.cpu .. " " .. prefix .. " BENCH_SEED=" .. 1000 + pair .. " " .. binaries[e] .. " worker.lua"
  local n = c.calls == 0 and 3 or opts.batches
  for _, value in ipairs({
    c.file,
    c.name,
    c.kind,
    c.size,
    "time",
    opts.ms,
    expected[c.id],
    1,
    n,
    c.calls,
    "fixed",
    1729,
  }) do
    cmd = cmd .. " " .. quote(value)
  end
  local pipe = assert(io.popen(cmd .. " </dev/null 2>&1"))
  coroutine.yield()
  local text = readpipe(pipe, c.id .. " " .. e)
  local first, w, calls, times = text:match("^(%d+) (%d+) (%d+) ([%d,]+)\n$")
  w, calls = tonumber(w), tonumber(calls)
  assert(
    calls and calls > 0 and (c.calls == 0 and w > 0 or c.calls == calls and w == 0),
    "unexpected worker schedule for " .. c.id .. " " .. e .. ": " .. text:sub(1, 200)
  )
  local values = {}
  for x in times:gmatch("%d+") do
    assert(tonumber(x) > 0, "batch below timer resolution")
    values[#values + 1] = x
  end
  assert(#values == n and table.concat(values, ",") == times, "invalid worker batches")
  return { first = first, warmup = w, calls = calls, times = times }
end
-- One outstanding child per CPU, no overlap between A and B on a CPU.
local function parallel(fn)
  local slots = {}
  for i = 1, math.min(#cases, #cpus) do
    slots[i] = coroutine.create(fn)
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
end
if opts.calls == 0 then
  parallel(function(cpu)
    for _, c in ipairs(cases) do
      if c.cpu == cpu then
        local p = measure(c, "A", 0)
        c.calls = p.calls
        out:write("# pilot ", c.id, " ", p.calls, " ", p.first, " ", p.warmup, " ", p.times, "\n")
      end
    end
  end)
end
out:write(
  "case\tsplit\tcpu\tpair\torder\tcalls\tfirst_a_us\tfirst_b_us\tbatches_a_us\tbatches_b_us\n"
)
parallel(function(cpu)
  for pair, list in ipairs(design) do
    for _, item in ipairs(list) do
      local c = item.case
      if c.cpu == cpu then
        local samples = {}
        for e in item.order:gmatch(".") do
          samples[e] = measure(c, e, pair)
        end
        local a, b = samples.A, samples.B
        out:write(
          table.concat(
            { c.id, c.split, cpu, pair, item.order, c.calls, a.first, b.first, a.times, b.times },
            "\t"
          ),
          "\n"
        )
      end
    end
    out:flush()
  end
end)
assert(signature() == sig, "sources or binaries changed during measurement")
out:write("# completed=", #cases * opts.pairs, "\n")
assert(out:flush())
io.stderr:write(
  ("%d cases, %d checked pairs, %d measured processes\n"):format(
    #cases,
    #cases * opts.pairs,
    2 * #cases * opts.pairs
  )
)
