-- Runs under all three dialects. Use precisely the primary loader, sandboxed
-- module paths and oracle, including full output checks after measurement.
local dir, n, profile, data, path, name, kind, size, expected = ...
local clock, write, open = os.clock, io.write, io.open
local c, a
if dir ~= "-" then
  c = assert(open(dir .. "/ctl", "w"))
  a = assert(open(dir .. "/ack", "r"))
end
local function control(msg)
  if not c then
    return
  end
  assert(c:write(msg, "\n"))
  assert(c:flush())
  -- Some perf versions terminate their newline-delimited ack with a NUL.
  local first = assert(a:read(1))
  if first == "\0" then
    first = assert(a:read(1))
  end
  assert(first == "a" and a:read(3) == "ck\n", "unexpected perf acknowledgement")
end
local function loadChecked()
  local f = assert(open("worker.lua"))
  local source = f:read("*a")
  f:close()
  local prefix = assert(
    source:match("^(.-)\nlocal start = clock%(%)\nlocal first = checked%(%)"),
    "worker entry point changed"
  )
  local loadfn = loadstring or load
  return assert(loadfn(prefix .. "\nreturn checked, verify", "@worker.lua"))(
    path,
    name,
    kind,
    size,
    "time",
    0,
    expected,
    0,
    0,
    0,
    profile,
    data
  )
end
local checked, verify = loadChecked()
n = assert(tonumber(n))
local function batch()
  local t = clock()
  for i = 1, n do
    checked()
  end
  return clock() - t
end
checked()
batch()
control("enable")
local elapsed = batch()
control("disable")
local rss = "-"
local f = open("/proc/self/status")
if f then
  rss = f:read("*a"):match("VmHWM:%s*(%d+)%s+kB") or "-"
  f:close()
end
if verify then
  checked(true)
end
assert(elapsed > 0, "below timer resolution, increase the call count")
write(("measured %.0f %s\n"):format(elapsed * 1e6, rss))
