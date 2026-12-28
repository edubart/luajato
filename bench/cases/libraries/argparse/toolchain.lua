-- train
local M = {}
local argparse = require("argparse")

function M.argparse_build_definitions()
  local cli = argparse("build")
  cli:option("-D --define"):count("*"):action(function(args, key, pair)
    local name, value = pair:match("^(%w+)=(.*)$")
    local defs = args[key] or {}
    defs[name] = value
    args[key] = defs
  end)
  cli:flag("-v --verbose"):count("*")
  local total = 0
  for i = 1, 120 do
    local ok, t = cli:pparse({ "-vvv", "-DNAME=widget", "-DVER=1", "--define=VER=" .. i })
    assert(ok and t.verbose == 3 and t.define.VER == tostring(i) and t.define.NAME == "widget")
    total = total + tonumber(t.define.VER)
  end
  return total
end

function M.argparse_coordinate_sets()
  local cli = argparse("draw")
  cli:option("-p --point"):args(2):count("+"):convert(tonumber):action("concat")
  cli:option("--fill"):choices({ "red", "blue", "green" }):default("blue")
  local n = 0
  for i = 1, 120 do
    local ok, t = cli:pparse({ "-p", "0", "0", "-p", tostring(i), "0", "-p", "0", tostring(i) })
    assert(ok and #t.point == 6 and t.fill == "blue")
    local v = t.point
    assert(v[1] == 0 and v[2] == 0 and v[3] == i and v[4] == 0 and v[5] == 0 and v[6] == i)
    n = n + v[3] * v[6]
  end
  return n
end

function M.argparse_nested_actions()
  local cli = argparse("workspace")
  local db = cli:command("dataset"):command_target("verb")
  db:command("import"):option("--format"):choices({ "csv", "tsv" }):default("csv")
  db:command("clear"):flag("--all")
  cli:option("-C --directory"):default(".")
  local total = 0
  for i = 1, 150 do
    local tokens = i % 2 == 1 and { "dataset", "import", "--format", "tsv" }
      or { "-C", "src", "dataset", "clear", "--all" }
    local ok, r = cli:pparse(tokens)
    assert(ok and r.dataset)
    if i % 2 == 1 then
      assert(r.verb == "import" and r.format == "tsv" and r.directory == ".")
      total = total + i
    else
      assert(r.verb == "clear" and r.all and r.directory == "src")
    end
  end
  return total
end

-- Generate completions in memory only. The generated shell code is never run.
function M.argparse_completion()
  local cli = argparse("canvas")
  for _, name in ipairs({ "resize", "preview", "render", "crop", "blur", "rotate" }) do
    local c = cli:command(name, "Apply " .. name)
    c:option("--format"):choices({ "svg", "png", "webp" })
    c:option("--output")
    c:flag("--verbose")
  end
  local total = 0
  for i = 1, 18 do
    local text = cli:get_bash_complete()
    assert(
      text:find("rotate", 1, true) and text:find("webp", 1, true) and text:find("--output", 1, true)
    )
    total = total + #text
  end
  return total
end
return M
