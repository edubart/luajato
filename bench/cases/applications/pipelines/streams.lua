-- evaluation
local M = {}
-- Replay deterministic events through stateful consumers.
local events = {}
local state = 37
for i = 1, 6000 do
  state = state * 48271 % 2147483647
  events[i] = { time = i, user = state % 273 + 1, item = i * 11 % 103 + 1, qty = state % 13 + 1 }
end
function M.windowed_join()
  local seen = {}
  local s = 0
  for _, e in ipairs(events) do
    local row = seen[e.user] or {}
    local prev = row[e.item]
    if prev and e.time - prev.time < 2500 then
      s = s + e.qty * prev.qty
    end
    row[e.item] = e
    seen[e.user] = row
  end
  return s
end
function M.rate_limit()
  local buckets = {}
  local allowed = 0
  for _, e in ipairs(events) do
    local b = buckets[e.user] or { t = 0, tokens = 20 }
    b.tokens = math.min(20, b.tokens + (e.time - b.t) / 50)
    b.t = e.time
    if b.tokens >= e.qty then
      allowed = allowed + e.qty
      b.tokens = b.tokens - e.qty
    end
    buckets[e.user] = b
  end
  return allowed
end
function M.top_products()
  local counts = {}
  for _, e in ipairs(events) do
    counts[e.item] = (counts[e.item] or 0) + e.qty
  end
  local top = {}
  for i, n in ipairs(counts) do
    local pos = 1
    while pos <= #top and top[pos].sales >= n do
      pos = pos + 1
    end
    if pos <= 10 then
      table.insert(top, pos, { item = i, sales = n })
      top[11] = nil
    end
  end
  local s = 0
  for i, v in ipairs(top) do
    s = s + i * v.sales + v.item
  end
  return s
end
function M.sessionize()
  local last = {}
  local sessions, duration = 0, 0
  for _, e in ipairs(events) do
    local t = last[e.user]
    if not t or e.time - t > 250 then
      sessions = sessions + 1
    else
      duration = duration + e.time - t
    end
    last[e.user] = e.time
  end
  return sessions .. "/" .. duration
end
function M.event_bus()
  local subscriptions = {}
  local totals = {}
  for i = 1, 64 do
    totals[i] = 0
    for k = i % 7, 16, 3 do
      local list = subscriptions[k] or {}
      list[#list + 1] = function(e)
        totals[i] = totals[i] + e.qty
      end
      subscriptions[k] = list
    end
  end
  for _, e in ipairs(events) do
    for _, fn in ipairs(subscriptions[e.item % 17]) do
      fn(e)
    end
  end
  local s = 0
  for i, v in ipairs(totals) do
    s = s + i * v
  end
  return s
end
return M
