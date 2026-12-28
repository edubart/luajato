-- evaluation
local M = {}
local compile = loadstring or load
local src = "local x=0\n" .. ("x=x+3\n"):rep(80) .. "return x"
function M.compile_source()
  local s = 0
  for i = 1, 80 do
    local f = assert(compile(src))
    s = s + f()
  end
  return s
end
function M.load_binary()
  local data = string.dump(assert(compile(src)))
  local s = 0
  for i = 1, 400 do
    s = s + assert(compile(data))()
  end
  return s
end
function M.dump_binary()
  local f = assert(compile(src))
  local s = 0
  for i = 1, 250 do
    local b = string.dump(f)
    assert(#b > 100)
    s = s + assert(compile(b))()
  end
  return s
end
function M.reader()
  local s = 0
  for i = 1, 50 do
    local pos = 1
    local function read()
      if pos > #src then
        return
      end
      local str = src:sub(pos, pos + 18)
      pos = pos + 19
      return str
    end
    s = s + assert(load(read))()
  end
  return s
end
function M.syntax_errors()
  local s = 0
  for i = 1, 200 do
    local f, e = compile("local function f" .. i .. "() return end end")
    if not f and type(e) == "string" then
      s = s + 1
    end
  end
  assert(s == 200)
  return s
end
function M.require_cached()
  local s = 0
  package.preload.demo = function()
    return { v = 3 }
  end
  for i = 1, 15000 do
    s = s + require("demo").v
  end
  return s
end
function M.reload()
  local s = 0
  package.preload.plugin = function()
    return function(x)
      return x * 3
    end
  end
  for i = 1, 1500 do
    package.loaded.plugin = nil
    local f = require("plugin")
    s = s + f(i)
  end
  return s
end
return M
