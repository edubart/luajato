-- Read-only Linux preflight. Adapted to run without root or perf permissions.
local cpus = assert(arg[1], "usage: lua5.5 tools/host.lua CPU[,CPU...] [--strict]")
assert(
  cpus:match("^[%d,]+$") and not cpus:match("^,") and not cpus:match(",$") and not cpus:match(",,"),
  "bad CPU list"
)
local function read(path)
  local f <close> = io.open(path)
  if f then
    return f:read("a"):gsub("%s+$", "")
  end
end
local function field(k, v)
  print(k .. " = " .. (v or "unavailable"))
end
local cpu = "/sys/devices/system/cpu/"
local function machine()
  local p = assert(io.popen("uname -smr"))
  local line = assert(p:read("l"))
  assert(p:close())
  return line
end
field("UTC", os.date("!%FT%TZ"))
field("Kernel", machine())
field("Processor", (read("/proc/cpuinfo") or ""):match("model name%s*:%s*([^\n]+)"))
field("Affinity allowed", (read("/proc/self/status") or ""):match("Cpus_allowed_list:%s*([^\n]+)"))
field("Load snapshot", read("/proc/loadavg"))
field("Isolated CPUs", read(cpu .. "isolated"))
field("Turbo disabled", read(cpu .. "intel_pstate/no_turbo"))
field("Hardware boost", read(cpu .. "cpufreq/boost"))
field("Memory total", (read("/proc/meminfo") or ""):match("MemTotal:%s*([^\n]+)"))
field("CPU quota", read("/sys/fs/cgroup/cpu.max"))
field("Transparent huge pages", read("/sys/kernel/mm/transparent_hugepage/enabled"))
local issues, assigned, cores = {}, {}, {}
local function warn(message)
  issues[#issues + 1] = message
end
local governors = {}
for id in cpus:gmatch("%d+") do
  assert(tostring(tonumber(id)) == id and not assigned[id], "invalid or repeated CPU")
  assigned[id] = true
  assert(os.execute("taskset -c " .. id .. " true"), "CPU unavailable " .. id)
  local root = cpu .. "cpu" .. id .. "/"
  local function get(s)
    return read(root .. s) or "?"
  end
  local socket, core = get("topology/physical_package_id"), get("topology/core_id")
  local siblings = get("topology/thread_siblings_list")
  local governor = get("cpufreq/scaling_governor")
  local max = get("cpufreq/cpuinfo_max_freq")
  local key = socket .. ":" .. core
  print(
    ("CPU %s   package %s   core %s   siblings %s   governor %s   max %s kHz"):format(
      id,
      socket,
      core,
      siblings,
      governor,
      max
    )
  )
  if socket == "?" or core == "?" then
    warn("missing physical core mapping")
  elseif cores[key] then
    warn("logical CPUs " .. cores[key] .. " and " .. id .. " share a physical core")
  end
  cores[key] = id
  governors[governor] = true
end
if
  not governors.performance
  or next(governors) ~= "performance"
  or next(governors, "performance")
then
  warn("governor differs from performance or could not be read")
end
local last = os.clock()
local step = math.huge
for i = 1, 20000 do
  local now = os.clock()
  if now > last then
    step = math.min(step, now - last)
  end
  last = now
end
field("Controller minimum observed clock step", ("%.3f microseconds"):format(step * 1e6))
for _, issue in ipairs(issues) do
  print("Warning: " .. issue)
end
if arg[2] == "--strict" and #issues > 0 then
  os.exit(2)
end
