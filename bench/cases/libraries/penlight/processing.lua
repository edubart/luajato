-- train
local M = {}

function M.multimap()
  local index = require("pl.MultiMap")()
  for i = 1, 5000 do
    index:set(i % 101, i)
  end
  local s = 0
  for k, list in pairs(index) do
    s = s + k * list:len() + list[1]
  end
  return s
end
function M.permutations()
  local iter = require("pl.permute").order_iter
  local n, s = 0, 0
  for a in iter({ 1, 2, 3, 4, 5, 6, 7 }) do
    n = n + 1
    s = s + a[1] * a[7]
  end
  assert(n == 5040)
  return s
end
function M.sip_parser()
  local parse = assert(require("pl.sip").compile("ref=$S{file}:$d{line}"))
  local s = 0
  for i = 1, 1200 do
    local out = {}
    assert(parse("ref=src/main.lua:" .. i, out))
    s = s + out.line + #out.file
  end
  return s
end
function M.template()
  local tmpl = require("pl.template")
  local result = assert(tmpl.substitute("# for i=1,n do\n<li>$(i*2)</li>\n# end\n", { n = 900 }))
  assert(result:find("<li>1800</li>", 1, true))
  return #result
end
function M.lazy_sequence()
  local seq = require("pl.seq")
  local itr = seq.filter(seq.range(1, 5000), function(i)
    return i % 5 == 1
  end)
  return seq.sum(seq.map(function(x)
    return x * x
  end, itr))
end
return M
