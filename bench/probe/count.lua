-- Instructions of checked cases on one or two LuaJato builds, without timing.
-- Fresh processes repeat exactly (shim.c), so one run per seed is enough and
-- a build that was counted before is read from .build/counts.
local usage = "count.lua A B-or-empty OUT JOBS SEEDS LIMIT CASE-IDS-FILE (see experiment.sh count)"
local a, b, out, jobs, seeds, limit, idsfile = table.unpack(arg)
assert(idsfile, usage)
jobs, seeds, limit = tonumber(jobs), tonumber(seeds), tonumber(limit)
local BATCHES = 3 -- 'late' is the mean of the last two

local function quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end
local function command(s, may)
  local pipe = assert(io.popen(s .. " 2>&1"))
  local text = pipe:read("a")
  local ok = pipe:close()
  if not ok and not may then
    error(s .. " failed: " .. text:sub(1, 1500))
  end
  return (text:gsub("%s+$", "")), ok
end
local function sha(s)
  return command(s .. " | sha256sum"):sub(1, 16)
end

-- Calls per batch are frozen, so that they never depend on a clock: as many as
-- took 5 million instructions when the table was made. Cases not listed: one.
local calls = {}
for line in io.lines("probe/calls.tsv") do
  local id, n = line:match("^(%S+)\t(%d+)$")
  calls[id] = tonumber(n)
end
local expected, info = dofile("expected.lua"), {}
for _, c in ipairs(dofile("catalog.lua")) do
  info[c.id] = c
  c.calls = calls[c.id] or 1
end
local ids = {}
for id in io.lines(idsfile) do
  ids[#ids + 1] = assert(info[id], "unknown case " .. id).id
end

-- the backend: the CPU's counter, else QEMU with count.c
local dir = os.getenv("PROBE_DIR") -- built by experiment.sh
local shim = dir .. "/shim.so"
local qemu, backend = os.getenv("BENCH_QEMU"), "perf"
if not qemu then
  qemu = command("command -v qemu-x86_64 || true")
end
local base = "env -i PATH=\"$PATH\" LC_ALL=C TZ=UTC timeout -k 2 %d setarch -R "
local _, counts = command(
  base:format(10) .. "env LD_PRELOAD=" .. shim .. " BENCH_COUNT=/dev/null " .. quote(a) .. " -e 'os.clock()'",
  true
)
if not counts then
  backend = "qemu"
  assert(
    qemu ~= "" and command("test -x " .. quote(qemu) .. " && test -f " .. dir .. "/count.so || echo no") == "",
    "No instruction counter on this machine, and no QEMU 9.2 or later. Set BENCH_QEMU to qemu-x86_64."
  )
end

-- Copies under paths of equal length: the path lies on the stack, whose addresses go into the hash seed.
local store = ".build/counts"
command("mkdir -p " .. store)
local suite = sha(
  "find cases catalog.lua worker.lua expected.lua probe -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum"
)
local function open(path)
  local key = sha("cat " .. quote(path))
  local build = { key = key, lua = store .. "/" .. key .. "/lua", rows = {} }
  if command("test -x " .. build.lua .. " || echo no") == "no" then
    local tmp = command("mktemp -d " .. store .. "/new.XXXXXXXX")
    command("cp " .. quote(path) .. " " .. tmp .. "/lua && chmod 755 " .. tmp .. "/lua")
    command("mv -T " .. tmp .. " " .. store .. "/" .. key .. " || rm -rf " .. tmp)
  end
  build.cache = store .. "/" .. key .. "/" .. suite .. "-" .. backend .. ".tsv"
  local f = io.open(build.cache)
  if f then
    for line in f:lines() do
      local id, seed, first, late, total = line:match("^(%S+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)$")
      if id then
        build.rows[id .. " " .. seed] = { tonumber(first), tonumber(late), tonumber(total) }
      end
    end
    f:close()
  end
  return build
end
local A = open(a)
local B = b ~= "" and open(b) or nil

local work = {}
for _, id in ipairs(ids) do
  for seed = 1, seeds do
    for _, build in ipairs(B and B.key ~= A.key and { A, B } or { A }) do
      if not build.rows[id .. " " .. seed] then
        work[#work + 1] = { build = build, case = info[id], seed = seed }
      end
    end
  end
end
-- cases of one call are the longest: they go first, so that none is left alone at the end
table.sort(work, function(x, y)
  if x.case.calls ~= y.case.calls then
    return x.case.calls < y.case.calls
  end
  if x.case.id ~= y.case.id then
    return x.case.id < y.case.id
  end
  return x.seed < y.seed or x.seed == y.seed and x.build == A and y.build ~= A
end)
local tmp = command("mktemp -d")
local function run(w, i) -- the shell command that writes i.out and i.marks
  local c = w.case
  local marks = tmp .. "/" .. i .. ".marks"
  local shimenv = { "LD_PRELOAD=" .. shim, "BENCH_SEED=" .. 1000 + w.seed }
  local cmd = base:format(120)
  if backend == "qemu" then
    -- without fast string moves, whose every byte would count
    cmd = cmd .. quote(qemu) .. " -cpu max,-erms,-fsrm -plugin " .. dir .. "/count.so,out=" .. marks
    for _, e in ipairs(shimenv) do
      cmd = cmd .. " -E " .. e
    end
    cmd = cmd .. " -E BENCH_COUNT=qemu"
  else
    cmd = cmd .. "env " .. table.concat(shimenv, " ") .. " BENCH_COUNT=" .. marks
  end
  cmd = cmd .. " " .. w.build.lua .. " worker.lua"
  for _, value in ipairs({ c.file, c.name, c.kind, c.size, "time", 1, expected[c.id], 1, BATCHES, c.calls, "fixed", 1729 }) do
    cmd = cmd .. " " .. quote(value)
  end
  return ("%s </dev/null >%s/%d.out 2>&1 || { echo %s; exit 255; }"):format(cmd, tmp, i, quote(c.id))
end
local function store_result(w, i)
  local m = {}
  for line in io.lines(tmp .. "/" .. i .. ".marks") do
    m[#m + 1] = tonumber(line)
  end
  -- the worker's own borders: first call, then every batch (a case may read the clock too)
  local extra = #m - (2 + 2 * BATCHES)
  assert(extra >= 0, "missing counts for " .. w.case.id)
  local late
  if extra == 0 then
    late = (m[6] - m[5] + m[8] - m[7]) // (2 * w.case.calls)
  else -- borders unknown: the mean of all calls
    late = (m[#m] - m[1]) // (1 + BATCHES * w.case.calls)
  end
  local row = { extra == 0 and m[2] - m[1] or late, math.max(1, late), m[#m] - m[1] }
  w.build.rows[w.case.id .. " " .. w.seed] = row
  return ("%s\t%d\t%d\t%d\t%d\n"):format(w.case.id, w.seed, table.unpack(row))
end
local ok, err = pcall(function()
  if #work == 0 then
    return
  end
  local f <close> = assert(io.open(tmp .. "/jobs", "w"))
  for i, w in ipairs(work) do
    f:write(run(w, i), "\0")
  end
  f:close()
  local text, fine = command(("xargs -0 -P %d -n 1 sh -c <%s/jobs"):format(jobs, tmp), true)
  assert(fine, "failed: " .. text:sub(1, 300) .. " " .. command("cat $(ls -t " .. tmp .. "/*.out | head -1) | head -c 1000", true))
  local lines = { [A] = {}, [B or 0] = {} }
  for i, w in ipairs(work) do
    table.insert(lines[w.build], store_result(w, i))
  end
  for build, text in pairs(lines) do
    if build ~= 0 then
      local cache <close> = assert(io.open(build.cache, "a"))
      cache:write(table.concat(text))
    end
  end
end)
command("rm -rf " .. tmp)
assert(ok, err)

-- report
local function mean(list)
  local s = 0
  for _, x in ipairs(list) do
    s = s + math.log(x)
  end
  return math.exp(s / #list)
end
local rows = {}
for _, id in ipairs(ids) do
  local r = { id = id, split = info[id].split, speedup = 1 }
  local late, total, low, high = {}, {}, math.huge, 0
  r.a, r.b, r.ta, r.tb = 0, 0, 0, 0
  for seed = 1, seeds do
    local x = A.rows[id .. " " .. seed]
    local y = B and B.rows[id .. " " .. seed] or x
    late[seed], total[seed] = x[2] / y[2], x[3] / y[3]
    low, high = math.min(low, x[2]), math.max(high, x[2])
    r.a, r.b, r.ta, r.tb = r.a + x[2] / seeds, r.b + y[2] / seeds, r.ta + x[3] / seeds, r.tb + y[3] / seeds
  end
  r.late, r.total, r.seeds = mean(late), mean(total), high / low
  rows[#rows + 1] = r
end
do
  local f <close> = assert(io.open(out .. "/counts.tsv", "w"))
  f:write("case\tsplit\tcalls\tlate_a\tlate_b\tlate_ratio\ttotal_a\ttotal_b\ttotal_ratio\tseed_range\n")
  for _, r in ipairs(rows) do
    f:write(("%s\t%s\t%d\t%.0f\t%.0f\t%.5f\t%.0f\t%.0f\t%.5f\t%.3f\n"):format(
      r.id, r.split, info[r.id].calls, r.a, r.b, r.late, r.ta, r.tb, r.total, r.seeds))
  end
end
local groups, keys = {}, {}
local function add(key, r)
  if not groups[key] then
    groups[key] = { late = {}, total = {} }
    keys[#keys + 1] = key
  end
  table.insert(groups[key].late, r.late)
  table.insert(groups[key].total, r.total)
end
for _, r in ipairs(rows) do
  add("split/" .. r.split, r)
  add(r.id:match("^[^/]+"), r)
  add(r.id:match("^[^/]+/[^/]+"), r)
  add("all", r)
end
table.sort(keys)
do
  local f <close> = assert(io.open(out .. "/groups.tsv", "w"))
  f:write("group\tcases\tlate\ttotal\n")
  for _, k in ipairs(keys) do
    f:write(("%s\t%d\t%.5f\t%.5f\n"):format(k, #groups[k].late, mean(groups[k].late), mean(groups[k].total)))
  end
end
print(("instructions backend=%s cases=%d seeds=%d processes=%d A=%s B=%s"):format(
  backend, #rows, seeds, #work, A.key:sub(1, 12), B and B.key:sub(1, 12) or "-"))
local function change(r)
  return math.max(math.abs(math.log(r.late)), math.abs(math.log(r.total)))
end
if B then
  local fewer, more, varied = 0, 0, 0
  for _, r in ipairs(rows) do
    fewer = fewer + (r.total > 1.005 and 1 or 0)
    more = more + (r.total < 1 / 1.005 and 1 or 0)
  end
  print(("A/B late=%.4f total=%.4f, fewer in %d cases, more in %d, same within 0.5%% in %d"):format(
    mean(groups.all.late), mean(groups.all.total), fewer, more, #rows - fewer - more))
  table.sort(rows, function(x, y)
    local p, q = change(x), change(y)
    if p ~= q then
      return p > q
    end
    return x.id < y.id
  end)
  print("case\tlate\ttotal\tseed_range")
  for i = 1, math.min(limit, #rows) do
    local r = rows[i]
    if change(r) < 0.0005 then
      break
    end
    print(("%s\t%.4f\t%.4f\t%.2f"):format(r.id, r.late, r.total, r.seeds))
  end
else
  table.sort(rows, function(x, y)
    return x.seeds > y.seeds
  end)
  print("case\tlate_per_call\ttotal\tseed_range")
  for i = 1, math.min(limit, #rows) do
    local r = rows[i]
    print(("%s\t%.0f\t%.0f\t%.2f"):format(r.id, r.a, r.ta, r.seeds))
  end
end
