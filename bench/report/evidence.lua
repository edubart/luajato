-- Attach full experiments only after validating every selection and build.
return function(x)
  local tabs, cards, panels, raw = {}, {}, {}, {}
  local function add(key, title, metric, caption, content)
    tabs[#tabs + 1] = ('<button data-panel="%s" aria-pressed="%s">%s</button>'):format(
      key,
      tostring(#tabs == 0),
      title
    )
    cards[#cards + 1] = ('<a href="#research" data-panel="%s"><small>%s</small><b>%s</b>%s</a>'):format(
      key,
      title,
      metric,
      caption
    )
    panels[#panels + 1] = ('<div id="study-%s" class="experiment">%s</div>'):format(key, content)
  end
  function x.attach(name, text, label)
    assert(not text:find("<", 1, true) and not raw[name], "invalid embedded measurement")
    raw[name] = ('<script type="text/plain" id="file-%s">%s</script>'):format(name, text)
    return ('<button class="outline" data-file="%s">%s TSV ↓</button>'):format(name, label)
  end
  function x.executable(engine)
    return assert(
      x.run.raw:match("\n# " .. engine .. " [^\n]+ (%x+)\n"),
      "missing main engine " .. engine
    )
  end
  function x.table(head, rows, scroll)
    local function tr(tag, cols)
      local cells = {}
      for _, v in ipairs(cols) do
        cells[#cells + 1] = "<" .. tag .. ">" .. v .. "</" .. tag .. ">"
      end
      return "<tr>" .. table.concat(cells) .. "</tr>"
    end
    local lines = {}
    for i, row in ipairs(rows) do
      lines[i] = tr("td", row)
    end
    return '<div class="panel scroll mini '
      .. (scroll and "scan" or "")
      .. '"><table><thead>'
      .. tr("th", head)
      .. "</thead><tbody>"
      .. table.concat(lines, "\n")
      .. "</tbody></table></div>"
  end
  function x.inspect(id)
    assert(x.run.rows[id], "unrecognized workload " .. id)
    return ('<button class="inspect" data-open="%s">%s</button>'):format(id, id)
  end
  function x.median(t)
    local a = { table.unpack(t) }
    table.sort(a)
    return (a[(#a + 1) // 2] + a[#a // 2 + 1]) / 2
  end
  for _, key in ipairs({ "transfer", "horizon", "session", "coverage" }) do
    add(key, dofile(x.dir .. key .. ".lua")(x))
  end
  local outputs = {}
  for k in pairs(raw) do
    table.insert(outputs, k)
  end
  table.sort(outputs)
  for i, k in ipairs(outputs) do
    outputs[i] = raw[k]
  end
  return [[<div class="experiments">]] .. table.concat(cards) .. [[</div>]],
    [[<section id="research"><p class="eyebrow">Controlled experiments</p><h2>Does the result hold up?</h2>
 <p>These comparisons vary the timing protocol or workload mix and leave the headline scores unchanged. The overlap analysis reuses the primary timings. Stock Lua timings determined which cases enter the call panels. Select any workload name to open its original measurements.</p>
 <div class="enhanced seg experiments-nav">]]
      .. table.concat(tabs)
      .. "</div>"
      .. table.concat(panels)
      .. "</section>",
    table.concat(outputs, "\n")
end
