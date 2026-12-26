-- evaluation
-- Count survivors only after helper frames have returned and full collections
-- have completed. No case depends on heap size or the steps of the collector.
local M = {}
local function weak()
  return setmetatable({}, { __mode = "v" })
end
local function count(t)
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  return n
end
local function collect()
  collectgarbage("collect")
  collectgarbage("collect")
end

function M.suspended_roots()
  local live = weak()
  local function wait(i)
    local a = { value = i }
    live[i] = a
    coroutine.yield()
    return a.value
  end
  local function start()
    local pending = {}
    for i = 1, 384 do
      local co = coroutine.create(wait)
      assert(coroutine.resume(co, i))
      if i % 3 == 0 then
        pending[#pending + 1] = co
      end
    end
    return pending
  end
  local pending = start()
  collect()
  assert(count(live) == 128)
  local sum = 0
  for i, co in ipairs(pending) do
    local ok, v = coroutine.resume(co)
    assert(ok and v == i * 3)
    sum = sum + v
  end
  collect()
  assert(next(live) == nil)
  return sum
end

function M.shared_dag()
  local lookup = weak()
  local function construct()
    local base = {}
    for i = 1, 512 do
      base[i] = { id = i }
      lookup[i] = base[i]
    end
    local roots = {}
    for r = 1, 128 do
      local offsets = {}
      for j = 1, 12 do
        offsets[j] = base[(r + j - 2) % 128 + 1]
      end
      roots[r] = offsets
    end
    return roots
  end
  local function prune(roots)
    for i = 2, #roots do
      roots[i] = nil
    end
  end
  local root = construct()
  collect()
  assert(count(lookup) == 128)
  prune(root)
  collect()
  assert(count(lookup) == 12)
  local total = 0
  for j, v in ipairs(root[1]) do
    assert(v == lookup[j])
    total = total + v.id * j
  end
  return total
end

function M.cache_leases()
  -- Strong leases are refreshed in a ring. Expired values disappear from
  -- the weak cache, while explicit references must remain usable.
  local cache, leases = weak(), {}
  local function insert(i)
    local v = { i, i + 1 }
    cache[i] = v
    leases[i % 128 + 1] = v
  end
  local s = 0
  for block = 1, 6 do
    for i = (block - 1) * 384 + 1, block * 384 do
      insert(i)
    end
    collect()
    assert(count(cache) == 128 and cache[block * 384 - 128] == nil)
    for _, v in ipairs(leases) do
      assert(cache[v[1]] == v)
      s = s + v[2]
    end
  end
  return s
end

function M.revoked_closures()
  local live, leases = weak(), {}
  local function lease(i)
    local payload = { id = i }
    live[i] = payload
    return function(revoke)
      if revoke then
        payload = nil
      end
      return payload and payload.id
    end
  end
  for i = 1, 2400 do
    leases[i] = lease(i)
  end
  collect()
  assert(count(live) == 2400)
  for i = 1, 2400, 3 do
    assert(leases[i](true) == nil)
  end
  collect()
  assert(count(live) == 1600)
  local sum = 0
  for i, f in ipairs(leases) do
    local x = f()
    if i % 3 == 1 then
      assert(x == nil)
    else
      assert(x == i)
      sum = sum + x
    end
  end
  return sum
end

function M.detached_ring()
  -- Splice one circular list into two. Only the smaller cycle remains rooted.
  local live = weak()
  local function split()
    local cells = {}
    for i = 1, 3000 do
      cells[i] = { id = i }
      live[i] = cells[i]
    end
    for i = 1, #cells do
      local j = i % #cells + 1
      cells[i].next = cells[j]
      cells[j].prev = cells[i]
    end
    local a, b = cells[1000], cells[3000]
    a.next, b.next = b.next, a.next
    a.next.prev, b.next.prev = a, b
    return cells[1]
  end
  local root = split()
  collect()
  assert(count(live) == 1000)
  local sum, p = 0, root
  for i = 1, 1000 do
    assert(p.id == i and p.next.prev == p)
    sum = sum + p.id
    p = p.next
  end
  assert(p == root)
  return sum
end

function M.bursty_survivors()
  local survivors, epoch = {}, 0
  for _, n in ipairs({ 64, 256, 1024, 4096, 256, 64 }) do
    epoch = epoch + 1
    local batch = {}
    for i = 1, n do
      batch[i] = { id = i, stamp = epoch, point = { x = i + epoch, y = i - epoch } }
      if i % 64 == 0 then
        survivors[#survivors + 1] = batch[i]
      end
    end
    assert(batch[n].point.x - batch[n].point.y == 2 * epoch)
    collectgarbage("step", 12)
  end
  assert(#survivors == 90)
  local value = 0
  for _, r in ipairs(survivors) do
    assert(r.point.x + r.point.y == 2 * r.id)
    value = value + r.stamp * r.point.x
  end
  return value
end

function M.history_sharing()
  -- A bounded history of snapshots references immutable linked prefixes.
  local history = {}
  local tip
  for i = 1, 5000 do
    if i % 59 == 1 then
      tip = nil
    end
    tip = { value = i, parent = tip }
    history[i % 128 + 1] = tip
  end
  collect()
  local sum = 0
  for _, head in ipairs(history) do
    local node, n = head, 0
    while node do
      assert(node.value == head.value - n)
      n = n + 1
      sum = sum + node.value
      node = node.parent
    end
    assert(n == 1 + (head.value - 1) % 59)
  end
  return sum
end
return M
