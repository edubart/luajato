-- train
-- In-memory storage workloads. Fresh tables stand in for files on every invocation.
local M = {}

-- Snapshot readers interleave with writes. Keep just enough history for the
-- oldest active reader, verifying each result from the deterministic write order.
function M.version_store()
  local n, heads, reads = 127, {}, 0
  local function read(key, version)
    local v = heads[key]
    while v and v.stamp > version do
      v = v.prev
    end
    local last = version - (version - key) % n
    if last < 1 then
      assert(not v)
      return 0
    end
    assert(v.stamp == last and v.value == last * 17)
    return v.value
  end
  for t = 1, 3500 do
    local key = (t - 1) % n + 1
    heads[key] = { stamp = t, value = t * 17, prev = heads[key] }
    local oldest = math.max(0, t - 640)
    if t % 27 == 0 then
      for k = 1, n do
        local v = heads[k]
        while v and v.stamp > oldest do
          v = v.prev
        end
        if v then
          v.prev = nil
        end
      end
    end
    reads = reads + read(t * 37 % n + 1, oldest) + read(t * 13 % n + 1, t - (t % 163))
    assert(read(key, t) == 17 * t)
  end
  return reads
end

-- Compact overlapping sorted runs, including tombstones and superseded records.
function M.run_compaction()
  local runs, latest, cursor = {}, {}, {}
  for generation = 1, 12 do
    local run = {}
    runs[generation], cursor[generation] = run, 1
    for i = 1, 256 do
      local k = (i * 53 + generation * 73) % 509
      local r = { key = k, deleted = (k + generation) % 7 == 0, value = i * generation }
      latest[k] = r
      run[i] = r
    end
    table.sort(run, function(a, b)
      return a.key < b.key
    end)
  end
  local last, sum, consumed = -1, 0, 0
  while true do
    local best
    for j, run in ipairs(runs) do
      local head = run[cursor[j]]
      if head and (not best or head.key <= best.key) then
        best = head
      end
    end
    if not best then
      break
    end
    assert(best == latest[best.key] and best.key > last)
    last = best.key
    for j, run in ipairs(runs) do
      local head = run[cursor[j]]
      if head and head.key == last then
        cursor[j] = cursor[j] + 1
        consumed = consumed + 1
      end
    end
    if not best.deleted then
      sum = sum + last * best.value
    end
  end
  assert(consumed == 12 * 256)
  return sum
end

-- Maintain a secondary index during multi-row changes. Reverse the undo log
-- for an aborted batch, including transactions updating the same row twice.
function M.undo_log()
  local rows, buckets = {}, {}
  for i = 1, 19 do
    buckets[i] = {}
  end
  local function replace(id, group)
    if rows[id] then
      buckets[rows[id]][id] = nil
    end
    rows[id] = group
    buckets[group][id] = true
  end
  for id = 1, 641 do
    replace(id, id % 19 + 1)
  end
  local sum = 0
  for tx = 1, 300 do
    local log = {}
    for i = 1, 18 do
      local id = (tx * 23 + (i % 15) * 31) % 641 + 1
      log[i] = { id, rows[id] }
      replace(id, (tx * 53 + i) % 19 + 1)
    end
    if tx % 4 == 0 then
      for j = #log, 1, -1 do
        replace(log[j][1], log[j][2])
      end
    end
    local group = tx % 19 + 1
    for id in pairs(buckets[group]) do
      assert(rows[id] == group)
      sum = sum + tx * id
    end
  end
  local count = 0
  for g = 1, #buckets do
    for id in pairs(buckets[g]) do
      assert(rows[id] == g)
      count = count + 1
    end
  end
  assert(count == 641)
  return sum
end

-- Dictionary encoding with run lengths and a predicate pushed into the scan.
function M.column_scan()
  local codes, names, runs, amounts, expected = {}, {}, {}, {}, {}
  for i = 1, 5000 do
    local label = "store." .. math.floor(i / 17) % 29
    local code = codes[label]
    if not code then
      code = #names + 1
      names[code], codes[label], expected[label] = label, code, 0
    end
    local r = runs[#runs]
    if r and r.code == code then
      r.stop = i
    else
      runs[#runs + 1] = { code = code, stop = i }
    end
    local price = i * 137 % 1021
    amounts[i] = price
    if code % 3 ~= 1 and price >= 100 then
      expected[label] = expected[label] + price
    end
  end
  local totals, first = {}, 1
  for _, run in ipairs(runs) do
    local code = run.code
    if code % 3 ~= 1 then
      local sum = totals[code] or 0
      for i = first, run.stop do
        if amounts[i] >= 100 then
          sum = sum + amounts[i]
        end
      end
      totals[code] = sum
    end
    first = run.stop + 1
  end
  local sum = 0
  for code, label in ipairs(names) do
    assert((totals[code] or 0) == expected[label])
    sum = sum + code * expected[label]
  end
  assert(first == 5001 and #names == 29)
  return sum
end

-- Page-local slot IDs survive compaction of variable-length records.
function M.slotted_pages()
  local pages, refs = {}, {}
  for i = 1, 1800 do
    local value = tostring(i) .. ":" .. string.rep(string.char(65 + i % 26), i % 24 + 1)
    local p = pages[#pages]
    if not p or #p.bytes + #value > 512 then
      p = { bytes = "", slots = {} }
      pages[#pages + 1] = p
    end
    local slot = #p.slots + 1
    p.slots[slot] = { #p.bytes + 1, #value }
    p.bytes = p.bytes .. value
    refs[i] = { p, slot, value }
  end
  for i = 3, #refs, 3 do
    local r = refs[i]
    r[1].slots[r[2]] = false
  end
  for _, p in ipairs(pages) do
    local chunks, nextpos = {}, 1
    for _, slot in ipairs(p.slots) do
      if slot then
        chunks[#chunks + 1] = p.bytes:sub(slot[1], slot[1] + slot[2] - 1)
        slot[1] = nextpos
        nextpos = nextpos + slot[2]
      end
    end
    p.bytes = table.concat(chunks)
    assert(#p.bytes == nextpos - 1)
  end
  local sum = 0
  for i, r in ipairs(refs) do
    local p = r[1]
    local slot = p.slots[r[2]]
    if i % 3 == 0 then
      assert(not slot)
    else
      local value = p.bytes:sub(slot[1], slot[1] + slot[2] - 1)
      assert(value == r[3])
      sum = sum + #value * slot[1]
    end
  end
  return sum
end

return M
