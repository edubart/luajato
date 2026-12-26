-- The controller never runs measured code. Processes are serialized on one
-- CPU. Engine order rotates and each process has an adjacent paired control.
local function env(key, default)
  local s = os.getenv(key)
  return (s and s ~= "" and s) or default
end
local function integer(key, default, lo, hi)
  local n = math.tointeger(env(key, default))
  assert(n and n >= lo and n <= hi, "invalid " .. key)
  return n
end
local function shell(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end
local function command(s)
  local p = assert(io.popen(s .. " 2>&1"))
  local out = p:read("a")
  assert(p:close(), s .. " failed\n" .. out)
  return (out:gsub("\n$", ""))
end
local function executable(key, default)
  local path = env(key, default)
  if path:find("/") and path:sub(1, 1) ~= "/" then
    path = os.getenv("SESSION_CALLER") .. "/" .. path
  end
  return shell(path)
end
local cpu = env("CPU", "-")
assert(cpu == "-" or cpu:match("^%d+$"), "one CPU ID required")
local pin = cpu == "-" and "" or "taskset -c " .. cpu .. " "
local rounds = integer("ROUNDS", 5, 1, 1000)
local seed = integer("SEED", 812821, 1, 2147483646)
local windows = integer("WINDOWS", 32, 8, 128)
local requests = 32
local scenarios = { "checkout", "simulation", "storefront", "inventory" }
local engines = { "qlua", "stock", "luajit" }
local stock = io.open(".build/lua-stock")
local bin = {
  qlua = executable("QLUA", "qlua"),
  stock = stock and not env("STOCK") and "'.build/lua-stock'" or executable("STOCK", "lua5.5"),
  luajit = executable("LUAJIT", "luajit"),
}
if stock then
  stock:close()
end
if env("PGO") then
  bin.pgo = executable("PGO")
  engines[#engines + 1] = "pgo"
end
local host = command("uname -sm")
  .. " "
  .. command([[awk -F': ' '/^model name/{print $2;exit}' /proc/cpuinfo]])
local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ")
local suite = command(
  "sha256sum sessions/run.sh sessions/run.lua sessions/scenarios.lua sessions/worker.lua cases/libraries/documents/_lib/*.lua cases/libraries/game/_lib/*.lua cases/libraries/serialization/_lib/*.lua | sha256sum"
):match("^%x+")
local meta = { stamp .. " " .. host, "suite " .. suite }
local clean = 'env -i PATH="$PATH" '
local seen = {}
for _, key in ipairs(engines) do
  local exe = bin[key]
  local version = command(clean .. exe .. " -v")
  if key == "luajit" then
    assert(version:match("^LuaJIT 2%."))
    command(clean .. exe .. " -e 'assert(jit.status())'")
  else
    assert(version:match("^Lua 5%.5"))
    local probe = command(clean .. "LUA_JIT_STATS=1 " .. exe .. " -e ''")
    if key == "stock" then
      assert(probe == "", "expected stock Lua")
    else
      assert(
        probe:match("^%[jit%] tier2: candidates") and not probe:find("[jit] cost:", 1, true),
        "expected QLua release build"
      )
    end
  end
  local hash = command('sha256sum -- "$(command -v ' .. exe .. ')"'):match("^%x+")
  assert(hash and #hash == 64 and not seen[hash], "missing or duplicate binary")
  seen[hash] = true
  meta[#meta + 1] = key .. " " .. version .. " " .. hash
end
local dest = arg[1] .. "/"
local phases = {
  sessions = { "steady", "surge", "mixed", "return" },
  control = { "steady", "repeat2", "repeat3", "return" },
}
local files = {}
for kind in pairs(phases) do
  local f = assert(io.open(dest .. kind .. ".partial", "w"))
  files[kind] = f
  for _, m in ipairs(meta) do
    f:write("# ", m, "\n")
  end
  f:write(
    ("# sessions=1 arm=%s rounds=%d seed=%d windows=%d requests=%d cpu=%s engines=%s\n"):format(
      kind,
      rounds,
      seed,
      windows,
      requests,
      cpu,
      table.concat(engines, ",")
    )
  )
  f:write("scenario\tengine\tround\tseed\tphase\tcpu\trequests_per_window\twindows_us\tresult\n")
end
local function measure(name, key, r, input, kind)
  local cmd = ("%stimeout 60 %s%s sessions/worker.lua %s %d %s %d %d"):format(
    pin,
    clean,
    bin[key],
    name,
    input,
    kind,
    windows,
    requests
  )
  local out = command(cmd)
  local p = 0
  for line in (out .. "\n"):gmatch("([^\n]*)\n") do
    p = p + 1
    assert(line:match("^[%d,]+\t%d+$") and p <= 4, "invalid worker output: " .. line)
    files[kind]:write(
      table.concat({ name, key, r, input, phases[kind][p], cpu, requests, line }, "\t"),
      "\n"
    )
  end
  assert(p == 4, "incomplete session")
end
-- Jump beyond the 700k draws needed even by a maximum-size fixture.
local stride = 48271
for _ = 1, 20 do
  stride = stride * stride % 2147483647
end
local input = seed
for r = 1, rounds do
  for s = 1, #scenarios do
    local name = scenarios[(s + r - 2) % #scenarios + 1]
    for k = 1, #engines do
      local key = engines[(k + s + 2 * r - 4) % #engines + 1]
      if (k + s + r) % 2 == 0 then
        measure(name, key, r, input, "sessions")
        measure(name, key, r, input, "control")
      else
        measure(name, key, r, input, "control")
        measure(name, key, r, input, "sessions")
      end
    end
  end
  io.stderr:write(("Session pairs completed round %d/%d, seed %d\n"):format(r, rounds, input))
  input = input * stride % 2147483647
end
for _, f in pairs(files) do
  f:write("# passed=", rounds * #scenarios * #engines * 4, " failed=0\n")
  assert(f:close())
end
dofile("sessions/results.lua")(dest .. "sessions.partial", dest .. "control.partial")
for kind in pairs(files) do
  assert(os.rename(dest .. kind .. ".partial", dest .. kind .. ".tsv"))
end
