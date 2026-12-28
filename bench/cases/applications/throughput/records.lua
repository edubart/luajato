-- evaluation
local M = {}

-- Xalan-style report transformation. The XML grammar is restricted to the
-- generated feed of self-closing records, with no attributes containing '<'.
local records = { "<catalog>" }
for i = 1, 720 do
  records[#records + 1] = string.format(
    '<item id="%d" group="%d" qty="%d" name="bolt &amp; nut %d"/>',
    i,
    i % 18 + 1,
    i * 97 % 53,
    i
  )
end
records[#records + 1] = "</catalog>"
local feed = table.concat(records)
function M.xml_transform()
  local groups = {}
  for attrs in feed:gmatch("<item%s+([^>]+)/>") do
    local record = {}
    for key, value in attrs:gmatch('(%w+)="([^"]+)"') do
      record[key] = value:gsub("&amp;", "&")
    end
    local k = tonumber(record.group)
    local group = groups[k] or { qty = 0 }
    local qty = tonumber(record.qty)
    if qty > 0 then
      group[#group + 1] = record
      group.qty = group.qty + qty
    end
    groups[k] = group
  end
  local out = {}
  for k = 1, 18 do
    local group = groups[k]
    table.sort(group, function(a, b)
      return tonumber(a.id) > tonumber(b.id)
    end)
    out[#out + 1] = '<section id="g' .. k .. '" total="' .. group.qty .. '">'
    for _, item in ipairs(group) do
      local title = item.name:gsub("&", "&amp;")
      out[#out + 1] = "<p>" .. title .. ": " .. item.qty .. "</p>"
    end
    out[#out + 1] = "</section>"
  end
  local html = table.concat(out)
  local n, sum = 0, 0
  for k, total, body in html:gmatch('<section id="g(%d+)" total="(%d+)">(.-)</section>') do
    local last, group_sum = 721, 0
    for id, qty in body:gmatch("<p>bolt &amp; nut (%d+): (%d+)</p>") do
      local id, qty = tonumber(id), tonumber(qty)
      assert(id < last and id % 18 + 1 == tonumber(k) and qty > 0 and qty == id * 97 % 53)
      last, group_sum = id, group_sum + qty
      n = n + 1
    end
    assert(group_sum == tonumber(total))
    sum = sum + tonumber(k) * group_sum
  end
  assert(n == 720 - math.floor(720 / 53))
  return sum + #html
end

-- Object serialization with shared references and cycles. Assign IDs lazily,
-- write a length-prefixed stream and resolve outgoing edges in a second pass.
function M.object_stream()
  local input = {}
  for i = 1, 1200 do
    input[i] = { name = "record\0" .. i, value = i % 241 }
  end
  for i, item in ipairs(input) do
    item.next = input[i % 1200 + 1]
    item.jump = input[(i * 17) % 93 + 1]
  end
  local ids, nodes, bytes = {}, {}, {}
  local function encode_ref(item)
    if not ids[item] then
      nodes[#nodes + 1] = item
      ids[item] = #nodes
    end
    local id = ids[item]
    return string.char(math.floor(id / 256), id % 256)
  end
  encode_ref(input[1])
  local i = 1
  while i <= #nodes do
    local item = nodes[i]
    local a = encode_ref(item.next)
    local b = encode_ref(item.jump)
    bytes[i] = string.char(#item.name, item.value) .. item.name .. a .. b
    i = i + 1
  end
  local stream = table.concat(bytes)
  local decoded, pos = {}, 1
  while pos <= #stream do
    local length, value = stream:byte(pos, pos + 1)
    pos = pos + 2
    local name = stream:sub(pos, pos + length - 1)
    pos = pos + length
    local a, b, c, d = stream:byte(pos, pos + 3)
    pos = pos + 4
    decoded[#decoded + 1] = { name = name, value = value, next = 256 * a + b, jump = 256 * c + d }
  end
  assert(#decoded == #input and pos == #stream + 1)
  for _, item in ipairs(decoded) do
    item.next = assert(decoded[item.next])
    item.jump = assert(decoded[item.jump])
  end
  local current, sum = decoded[1], 0
  for i, item in ipairs(input) do
    assert(current.name == item.name and current.value == item.value)
    assert(current == decoded[ids[item]] and current.jump == decoded[ids[item.jump]])
    sum = sum + i * current.jump.value
    current = current.next
  end
  assert(current == decoded[1])
  return sum + #stream
end
return M
