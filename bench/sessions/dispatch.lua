-- Run from the suite root. Reuse the paired session inputs and binary.
local root = (arg[1] or ".build/sessions") .. "/"
local a, b = dofile("sessions/results.lua")(root .. "sessions.tsv", root .. "control.tsv")
local function command(cmd)
  local p = assert(io.popen(cmd .. " 2>&1"))
  local data = p:read("a")
  assert(p:close(), cmd .. " failed\n" .. data)
  return (data:gsub("\n$", ""))
end
local exe = "'" .. (os.getenv("QLUA") or "qlua"):gsub("'", "'\\''") .. "'"
local binary = command('sha256sum -- "$(command -v ' .. exe .. ')"'):match("^%x+")
local source =
  command("sha256sum sessions/dispatch.lua sessions/dispatch-worker.lua | sha256sum"):match("^%x+")
local suite = command(
  "LC_ALL=C sh -c 'sha256sum sessions/run.sh sessions/run.lua sessions/scenarios.lua sessions/worker.lua cases/libraries/documents/_lib/*.lua cases/libraries/game/_lib/*.lua cases/libraries/serialization/_lib/*.lua | sha256sum'"
):match("^%x+")
assert(a.raw:match("\n# suite (%x+)\n") == suite, "session sources changed")
assert(a.raw:match("\n# qlua [^\n]+ (%x+)\n") == binary, "QLua executable changed")
assert(a.requests == 32)
local out = assert(io.open(root .. "dispatch.partial", "w"))
out:write(
  "# ",
  os.date("!%Y-%m-%dT%H:%M:%SZ"),
  "\n# suite ",
  suite,
  "\n# driver ",
  source,
  "\n# qlua ",
  binary,
  "\n"
)
out:write("# rounds=", a.rounds, " cpu=", a.cpu, " requests=", a.windows * 32, "\n")
out:write("engine\tround\tseed\tarm\tsteady_us\tsurge_us\tmixed_us\treturn_us\tresult\n")
local arms = { "steady", "wide", "shared", "typed", "native", "nativebase" }
local engines = { "qlua", "tier1", "off" }
local envs = { qlua = "", tier1 = "LUA_JIT_TIER=1 ", off = "LUA_JIT=0 " }
local pin = a.cpu == "-" and "" or "taskset -c " .. a.cpu .. " "
for r, seed in ipairs(a.seeds) do
  for i = 1, #arms do
    local arm = arms[(r + i - 2) % #arms + 1]
    for j = 1, #engines do
      local e = engines[(i + j + 2 * r - 4) % #engines + 1]
      local cmd = ('%stimeout 60 env -i PATH="$PATH" %s%s sessions/dispatch-worker.lua %d %s %d'):format(
        pin,
        envs[e],
        exe,
        seed,
        arm,
        a.windows
      )
      local text = command(cmd)
      assert(text:match("^%d+\t%d+\t%d+\t%d+\t[%d,]+$"), "invalid worker output " .. text)
      out:write(table.concat({ e, r, seed, arm, text }, "\t"), "\n")
    end
  end
end
out:write("# passed=", a.rounds * #arms * #engines, " failed=0\n")
assert(out:close())
dofile("sessions/dispatch-results.lua")(root .. "dispatch.partial", a, nil, b)
assert(os.rename(root .. "dispatch.partial", root .. "dispatch.tsv"))
