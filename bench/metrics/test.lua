local perf = dofile("metrics/events.lua")
local hf = dofile("metrics/hyperfine.lua")
assert(perf.spec == "cycles:u,instructions:u,cache-references:u,cache-misses:u,branch-misses:u")
local core = "50;;cpu_core/cycles/u;120;99.10;\n"
local inactive = "<not counted>;;cpu_atom/cycles/u;0;0.00;\n"
local data, n = perf.parse(core .. inactive .. "0;;cpu_core/branch-misses/u;100;97.00;\n")
assert(n == 2 and data == "50\t-\t-\t-\t0\t97.00\tcpu_core")
assert(not pcall(perf.parse, core .. core))
assert(not pcall(perf.parse, core .. "52;;cpu_atom/instructions/u;120;100.00;\n"))
assert(perf.parse("<not supported>;;cycles:u;0;0.00;\n") == "-\t-\t-\t-\t-\t-\t-")
assert(perf.parse("3;;instructions:u;42;100.00;\n") == "-\t3\t-\t-\t-\t100.00\tcpu")
local example = [[
{"schema_version":2,"results":[{"measurements":[{
  "time_wall_clock":{"value":120,"unit":"second"},
  "time_cpu":{"value":0.0023,"unit":"second"},
  "memory_peak_resident":{"value":1048576,"unit":"byte"},
  "cpu_cycles":{"value":101},"instructions":{"value":211},
  "cache_references":{"value":19},"cache_misses":{"value":0},
  "branch_misses":{"value":4},"exit_code":0
}]}]}]]
local line, num = hf.parse(example)
assert(line == "101\t211\t19\t0\t4\t-\thyperfine\t2300\t1024" and num == 5)
local zero = example:gsub("101", "0"):gsub("211", "0")
assert(hf.parse(zero) == "-\t-\t-\t-\t-\t-\t-\t2300\t1024")
assert(not pcall(hf.parse, example:gsub("time_cpu", "bad_clock")))
assert(not pcall(hf.parse, example:gsub('"exit_code":0', '"exit_code":1')))

-- Verify batch normalization, missing values and the PMU duty-cycle rule.
local results = dofile("metrics/results.lua")
local path = os.tmpname()
local function sample(pct, process)
  local f = assert(io.open(path, "w"))
  f:write(
    "# date host\n# metrics=1 backend=",
    process and "hyperfine" or "perf",
    " rounds=1 cases=1 engines=luajato cpus=0 calls=2\n",
    process and "# hyperfine 2.0.0\n" or "# perf version 1\n",
    "# input=fixed data=1729 threshold=default\n# schedule automatic\n"
  )
  for _, name in ipairs({ "baseline", "suite", "driver", "luajato" }) do
    f:write("# ", name, " ", string.rep("a", 64), "\n")
  end
  f:write(
    perf.columns,
    process and "\tprocess_cpu_us\tprocess_peak_kib" or "",
    "\na/b/c\tluajato\t1\t0\t2\t3200\t2000\t",
    process or ("100\t200\t0\t0\t4\t" .. pct .. "\tcpu"),
    "\n# passed=1 failed=0\n"
  )
  f:close()
  local m = results.load(path)
  return m.rows["a/b/c"].engines.luajato.stats, m
end
local s, m = sample("95.00")
assert(m.complete == 1 and s.peak_kib == 2000 and s.cpu_us == 1600)
assert(s.cycles == 50 and s.instructions == 100 and s.ipc == 2)
assert(s.cache_misses == 0 and s.cache_pct == nil and s.branch_mpki == 20)
s, m = sample("94.99")
assert(m.low == 1 and s.cpu_us == 1600 and not s.ipc and not s.cycles)
assert(not pcall(sample, "101"))
-- Hyperfine retains process totals. Both tools must report the same rate
-- from equal counts, despite their different measurement windows.
s, m = sample(nil, "100\t200\t0\t0\t4\t-\thyperfine\t8100\t2048")
assert(
  m.complete == 1 and s.cpu_us == 1600 and s.process_cpu_us == 8100 and s.process_peak_kib == 2048
)
assert(s.cycles == 100 and s.instructions == 200 and s.ipc == 2)
assert(s.branch_misses == 4 and s.branch_mpki == 20)
s, m = sample(nil, hf.parse(zero))
assert(m.complete == 0 and not s.branch_misses and not s.branch_mpki)
os.remove(path)
