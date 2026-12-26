-- train
local M = {}

function M.slaxml_namespace_filter()
  local dom = require("slaxdom")
  local source = { '<r xmlns:tmp="urn:preview">' }
  local wanted = { "<r>" }
  for i = 1, 90 do
    local row = '<row key="' .. i .. '">A &amp; B</row>'
    source[#source + 1] = row .. "<tmp:note>draft</tmp:note>"
    wanted[#wanted + 1] = row
  end
  source[#source + 1] = "</r>"
  wanted[#wanted + 1] = "</r>"
  local tree = dom:dom(table.concat(source))
  assert(#tree.root.el == 180)
  local text = dom:xml(tree, { omit = { "urn:preview" } })
  assert(text == table.concat(wanted))
  return #text
end

function M.slaxml_embedded_text()
  local source = "<updates>"
    .. ("<event><![CDATA[amount<5 && visible]]>&#65;&#66;&#67;&amp;</event>"):rep(180)
    .. "</updates>"
  local literals, labels = 0, 0
  local parser = require("slaxml"):parser({
    text = function(value, literal)
      if literal then
        assert(value == "amount<5 && visible")
        literals = literals + 1
      else
        assert(value == "ABC&")
        labels = labels + #value
      end
    end,
  })
  parser:parse(source)
  assert(literals == 180 and labels == 720)
  return literals + labels
end

function M.markdown_release_notes()
  local markdown = require("markdown")
  local doc = { "# Changes\n\n" }
  for i = 1, 20 do
    doc[#doc + 1] = "## Release " .. i .. "\n\n> See [details][manual].\n\n    local x = a < b\n\n"
  end
  doc[#doc + 1] = "[manual]: /docs/guide\n"
  local html = markdown(table.concat(doc))
  local _, links = html:gsub('href="/docs/guide"', "")
  local _, code = html:gsub("a &lt; b", "")
  local _, quotes = html:gsub("<blockquote>", "")
  assert(links == 20 and code == 20 and quotes == 20)
  return #html
end

function M.etlua_components()
  local et = require("etlua")
  local render = assert(
    et.compile(
      "<% for _,p in ipairs(items) do if p.visible then %><i><%= format(p) %></i><% end end %>"
    )
  )
  local rows, wanted = {}, {}
  for i = 1, 650 do
    rows[i] = { name = "Box <" .. i .. ">", visible = i % 3 ~= 0 }
    if i % 3 ~= 0 then
      wanted[#wanted + 1] = "<i>Sale &amp; Box &lt;" .. i .. "&gt;</i>"
    end
  end
  local out = render({
    items = rows,
    format = function(p)
      return "Sale & " .. p.name
    end,
  })
  assert(out == table.concat(wanted))
  return #out
end

function M.peg_log_records()
  local p = require("lulpeg")
  local digits = p.R("09") ^ 1
  local path = p.P("/") * p.R("az") ^ 1
  local record = p.Ct(p.Cg(p.C(path), "path") * ":" * p.Cg(p.C(digits) / tonumber, "status") * "\n")
  local parse = p.Ct(record ^ 1) * -p.P(1)
  local raw = ("/home:200\n/items:304\n/tags:404\n"):rep(110)
  assert(not parse:match(raw .. "bad"))
  local rows = parse:match(raw)
  assert(#rows == 330)
  local s = 0
  local expected = { ["/home"] = 200, ["/items"] = 304, ["/tags"] = 404 }
  for _, r in ipairs(rows) do
    assert(r.status == expected[r.path])
    s = s + r.status
  end
  assert(s == 99880)
  return s
end
return M
