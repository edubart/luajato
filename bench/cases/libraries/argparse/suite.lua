-- train
local M = {}
local function cli()
  local p = require("argparse")("tool", "demonstration")
  p:flag("-v --verbose")
  p:option("-j --jobs"):convert(tonumber):default("1")
  p:option("-I --include"):count("*")
  p:argument("input")
  return p
end
function M.argparse_options()
  local p, s = cli(), 0
  for i = 1, 150 do
    local ok, a = p:pparse({ "-v", "-j", tostring(i), "-I", "test", "-I", "tmp", "app.lua" })
    assert(ok and a.verbose and #a.include == 2)
    assert(
      a.input == "app.lua" and a.jobs == i and a.include[1] == "test" and a.include[2] == "tmp"
    )
    s = s + a.jobs
  end
  return s
end
function M.argparse_help()
  local s = 0
  for i = 1, 40 do
    local p = cli()
    p:command("build", "build a project")
    s = s + #p:get_help()
  end
  return s
end
function M.argparse_errors()
  local p, s = cli(), 0
  for i = 1, 60 do
    local ok, msg = p:pparse({ "--verbase", "file" })
    assert(not ok and msg:find("verbase"))
    s = s + #msg
  end
  return s
end
function M.argparse_commands()
  local p = require("argparse")("project")
  p:command_target("action")
  p:command("build"):option("--mode"):choices({ "debug", "release" }):default("debug")
  p:command("run"):argument("script")
  local total = 0
  for i = 1, 120 do
    local cmd = i % 2 == 0 and { "run", "suite.lua" } or { "build", "--mode", "release" }
    local ok, r = p:pparse(cmd)
    assert(ok and r.action == cmd[1])
    total = total + #(r.script or r.mode)
  end
  return total
end

function M.argparse_conflicts()
  local p = require("argparse")("copy")
  p:mutex(p:flag("--overwrite"), p:flag("--skip"))
  p:argument("files"):args("+")
  local n = 0
  for i = 1, 120 do
    local ok, r =
      p:pparse(i % 2 == 0 and { "--skip", "a", "b" } or { "--overwrite", "--skip", "a" })
    if ok then
      assert(r.skip and #r.files == 2)
      n = n + i
    else
      assert(r:find("overwrite"))
    end
  end
  return n
end

function M.argparse_construction()
  local s = 0
  for i = 1, 50 do
    local p = cli()
    local ok, r = p:pparse({ "--", "-input-" .. i })
    assert(ok and r.jobs == 1 and r.input:sub(1, 1) == "-")
    s = s + #r.input
  end
  return s
end
return M
