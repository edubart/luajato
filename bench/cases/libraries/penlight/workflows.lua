-- train
local M = {}

function M.metric_stream()
  local input = require("pl.input")
  local buffer = require("pl.stringio").create()
  for i = 1, 550 do
    buffer:writef("sample %d value %d\n", i, 3 * i)
  end
  local values = input.numbers(require("pl.stringio").open(buffer:value()))
  local sum, count = 0, 0
  for index in values do
    local value = values()
    count = count + 1
    assert(index == count and value == 3 * index)
    sum = sum + value
  end
  assert(count == 550)
  return sum
end

function M.shipment_batches()
  local List = require("pl.List")
  local shipments = List.range(1, 1200):map(function(i)
    return { id = i, route = i % 12, weight = i % 37 + 1 }
  end)
  local grouped = shipments:partition(function(row)
    return row.route
  end)
  local combined = 0
  for route = 0, 11 do
    local batch = grouped[route]
    assert(batch:len() == 100)
    batch:sort(function(a, b)
      return a.weight > b.weight
    end)
    local previous = math.huge
    for index, row in ipairs(batch) do
      assert(row.id % 12 == route and previous >= row.weight)
      previous = row.weight
      combined = combined + row.weight * index
    end
  end
  return combined
end

function M.inventory_delta()
  local tx = require("pl.tablex")
  local before, after = {}, {}
  for i = 1, 1000 do
    before["sku" .. i] = i
    after["sku" .. (i + 200)] = 2 * (i + 200)
  end
  local updates = tx.intersection(after, before)
  local changes = tx.difference(before, after, true)
  local n = 0
  for k, v in pairs(changes) do
    assert((before[k] == nil) ~= (after[k] == nil))
    n = n + v
  end
  assert(tx.size(changes) == 400 and tx.size(updates) == 800)
  for k, v in pairs(updates) do
    assert(v == before[k] * 2)
  end
  return n
end

function M.invoice_columns()
  local tx = require("pl.tablex")
  local prices, quantity, discount = {}, {}, {}
  for i = 1, 1800 do
    prices[i] = i * 100
    quantity[i] = 1 + i % 5
    discount[i] = i % 10
  end
  local totals = tx.mapn(function(p, q, d)
    return (p * q) * (100 - d) / 100
  end, prices, quantity, discount)
  local cents = 0
  assert(#totals == 1800)
  for i, v in ipairs(totals) do
    assert(v == i * (1 + i % 5) * (100 - i % 10))
    cents = cents + v
  end
  return math.floor(cents)
end

function M.settings_roundtrip()
  local pretty = require("pl.pretty")
  local tx = require("pl.tablex")
  local settings = {}
  for i = 1, 100 do
    settings[i] = { label = "screen-" .. i, enabled = i % 3 == 0, offset = { i, -i } }
  end
  local text = pretty.write(settings)
  local restored = assert(pretty.read(text))
  assert(tx.deepcompare(settings, restored))
  local checksum = 0
  for i, r in ipairs(restored) do
    if r.enabled then
      checksum = checksum + i * r.offset[2]
    end
  end
  return checksum
end
return M
