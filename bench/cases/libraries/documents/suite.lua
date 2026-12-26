-- train
local M = {}
local xml = "<catalog>"
  .. ('<item id="123"><name>Red &amp; blue</name><cost>32</cost></item>'):rep(200)
  .. "</catalog>"
function M.slaxml_sax()
  local sum = 0
  local p = require("slaxml"):parser({
    attribute = function(_, v)
      sum = sum + tonumber(v)
    end,
    text = function(t)
      sum = sum + #t
    end,
  })
  p:parse(xml)
  return sum
end
function M.slaxml_dom()
  local p = require("slaxdom")
  local dom = p:dom(xml, { stripWhitespace = true })
  local t = dom.root.kids
  assert(#t == 200)
  return #p:xml(dom, { sort = true })
end
function M.markdown()
  local md = require("markdown")
  local s = md(
    ("# Heading\n\n[URL](https://example.org) and *emphasis* with **bold**, `x*y`.\n\n* one\n* two\n\n"):rep(
      18
    )
  )
  assert(s:find("<em>emphasis</em>", 1, true))
  return #s
end
local template = "<ul><% for i=1,n do %><li><%= name %> #<%= i %></li><% end %></ul>"
function M.etlua_compile()
  local et = require("etlua")
  local s = 0
  for i = 1, 60 do
    local f = assert(et.compile(template .. i))
    s = s + #f({ n = 1, name = "row" })
  end
  return s
end
function M.etlua_render()
  local render = assert(require("etlua").compile(template))
  local html = render({ n = 1500, name = "A & B" })
  assert(html:find("A &amp; B"))
  return #html
end
function M.peg_captures()
  local p = require("lulpeg")
  local digits = p.R("09") ^ 1
  local row = p.Ct(p.C(digits) * (p.P(",") * p.C(digits)) ^ 0)
  local out = row:match("1" .. (",123"):rep(1500))
  assert(#out == 1501)
  return table.concat(out, "", 1, 6)
end
function M.peg_recursive()
  local p = require("lulpeg")
  local g = p.P({ "node", node = "(" * (p.V("node") + p.R("az") ^ 1) ^ 0 * ")" })
  local src = ("(((foo)bar)(abc(x)))"):rep(300)
  return (g ^ 1):match(src)
end
return M
