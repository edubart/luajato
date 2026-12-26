-- evaluation
local M = {}
local loadtext = loadstring or load
local form = "(fn square [x] (* x x))\n(var total 0)\n"
  .. ("(set total (+ total (square 13)))\n"):rep(80)
  .. "total"
function M.fennel_compile()
  local s = require("fennel").compileString(form)
  local result = assert(loadtext(s))()
  assert(result == 13520)
  return result
end
function M.fennel_eval()
  return require("fennel").eval("(var s 0) (for [i 1 5000] (when (= (% i 3) 0) (set s (+ s i)))) s")
end
function M.fennel_view()
  local a = {}
  for i = 1, 400 do
    a[i] = { foo = i, bar = { i, i + 1 } }
  end
  return #require("fennel").view(a, { ["one-line?"] = true })
end
local function teal(code)
  local tl = require("tl")
  local r = tl.process_string(code, false, tl.init_env(false, "off", "5.4"), "example.tl")
  assert(#r.syntax_errors == 0)
  return r
end
function M.teal_types()
  local r = teal("local x: integer = 1\n" .. ("x = x + 5\n"):rep(120) .. "return x")
  assert(#r.type_errors == 0)
  return assert(loadtext(require("tl").pretty_print_ast(r.ast, "5.4")))()
end
function M.teal_diagnostics()
  local r = teal("local x: integer = 1\n" .. ("x = 'bad'\n"):rep(60))
  assert(#r.type_errors > 0)
  return #r.type_errors
end
return M
