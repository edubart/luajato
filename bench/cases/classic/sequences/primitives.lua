-- evaluation
-- Serial execution of dependency patterns from CMU's parallel algorithms.
local M = {}
function M.list_ranking()
  -- Distance to the tail by doubling the span of each link every round.
  local n = 1709
  local child, rank, tmp, skip = {}, {}, {}, {}
  for i = 1, n do
    local id = i * 103 % n + 1
    child[id] = i == n and 0 or (i + 1) * 103 % n + 1
    rank[id] = i == n and 0 or 1
  end
  child[0], rank[0], tmp[0], skip[0] = 0, 0, 0, 0
  local span = 1
  while span < n do
    for i = 1, n do
      local j = child[i]
      skip[i], tmp[i] = child[j], rank[i] + rank[j]
    end
    child, rank, skip, tmp = skip, tmp, child, rank
    span = span * 2
  end
  local sum = 0
  for i = 1, n do
    local id = i * 103 % n + 1
    assert(rank[id] == n - i)
    sum = sum + id * rank[id]
  end
  return sum
end

function M.prefix_scan()
  -- Exclusive scan with an up-sweep and down-sweep over the same storage.
  local n = 8192
  local t = {}
  for i = 1, n do
    t[i] = i % 17 - 5
  end
  local stride = 1
  while stride < n do
    for i = stride * 2, n, stride * 2 do
      t[i] = t[i] + t[i - stride]
    end
    stride = stride * 2
  end
  t[n] = 0
  while stride > 1 do
    local half = stride / 2
    for i = stride, n, stride do
      t[i - half], t[i] = t[i], t[i] + t[i - half]
    end
    stride = half
  end
  local s, sum = 0, 0
  for i = 1, n do
    assert(t[i] == s)
    sum = sum + t[i]
    s = s + i % 17 - 5
  end
  return sum
end

function M.bitonic_network()
  local n = 1024
  local a = {}
  for i = 1, n do
    a[i] = i * 279 % n
  end
  local run = 2
  while run <= n do
    local gap = run / 2
    while gap >= 1 do
      for offset = 0, n - 1, 2 * gap do
        local ascending = offset % (2 * run) < run
        for i = offset + 1, offset + gap do
          local j = i + gap
          if (a[i] > a[j]) == ascending then
            a[i], a[j] = a[j], a[i]
          end
        end
      end
      gap = gap / 2
    end
    run = run * 2
  end
  local sum = 0
  for i = 1, n do
    assert(a[i] == i - 1)
    sum = sum + i * a[i]
  end
  return sum
end

-- Merge two ordered runs by splitting at the rank of a median element in
-- the opposite input. Both recursive calls write disjoint output ranges.
local function merge(a, left, right, b, lo, hi, out, dest)
  if right - left < hi - lo then
    return merge(b, lo, hi, a, left, right, out, dest)
  end
  if right < left then
    return
  end
  if hi < lo then
    for i = left, right do
      out[dest + i - left] = a[i]
    end
    return
  end
  local mid = math.floor((left + right) / 2)
  local l, r = lo, hi + 1
  while l < r do
    local k = math.floor((l + r) / 2)
    if b[k] < a[mid] then
      l = k + 1
    else
      r = k
    end
  end
  local pivot = dest + (mid - left) + (l - lo)
  out[pivot] = a[mid]
  merge(a, left, mid - 1, b, lo, l - 1, out, dest)
  merge(a, mid + 1, right, b, l, hi, out, pivot + 1)
end
function M.merge_by_rank()
  local a, b, out = {}, {}, {}
  for i = 1, 4100 do
    local t = i % 7 < 3 and a or b
    t[#t + 1] = i
  end
  merge(a, 1, #a, b, 1, #b, out, 1)
  local sum = 0
  for i = 1, 4100 do
    assert(out[i] == i)
    sum = sum + out[i]
  end
  return sum
end

local function find_all(text, pattern)
  local failure = { 0 }
  local k = 0
  for i = 2, #pattern do
    local b = pattern:byte(i)
    while k > 0 and pattern:byte(k + 1) ~= b do
      k = failure[k]
    end
    if pattern:byte(k + 1) == b then
      k = k + 1
    end
    failure[i] = k
  end
  local matches = {}
  k = 0
  for i = 1, #text do
    local b = text:byte(i)
    while k > 0 and pattern:byte(k + 1) ~= b do
      k = failure[k]
    end
    if pattern:byte(k + 1) == b then
      k = k + 1
    end
    if k == #pattern then
      matches[#matches + 1] = i - k + 1
      k = failure[k]
    end
  end
  return matches
end
function M.kmp_matches()
  local text = ("abababababacababababaca!"):rep(160)
  local sum = 0
  for _, pattern in ipairs({ "ababaca", "ababab", "ababababax", "!" }) do
    local matches = find_all(text, pattern)
    local pos = 1
    for _, m in ipairs(matches) do
      assert(m == text:find(pattern, pos, true))
      sum = sum + m
      pos = m + 1
    end
    assert(not text:find(pattern, pos, true))
  end
  return sum
end

function M.maximal_independent_set()
  -- Select disjoint local priority maxima in rounds, then discard their
  -- neighborhoods. Negative state marks vertices excluded by a neighbor.
  local n = 1200
  local adj, priority, state = {}, {}, {}
  for i = 1, n do
    adj[i], priority[i], state[i] = {}, i * 863 % 1201, 0
  end
  for i = 1, n do
    for _, distance in ipairs({ 1, 7, 11, 149 }) do
      local j = (i + distance - 1) % n + 1
      adj[i][#adj[i] + 1] = j
      adj[j][#adj[j] + 1] = i
    end
  end
  local live = n
  while live > 0 do
    local winners = {}
    for i = 1, n do
      if state[i] == 0 then
        local best = true
        for _, j in ipairs(adj[i]) do
          if state[j] == 0 and priority[j] > priority[i] then
            best = false
            break
          end
        end
        if best then
          winners[#winners + 1] = i
        end
      end
    end
    assert(#winners > 0)
    for _, i in ipairs(winners) do
      state[i], live = 1, live - 1
      for _, j in ipairs(adj[i]) do
        if state[j] == 0 then
          state[j], live = -1, live - 1
        end
      end
    end
  end
  local sum = 0
  for i, s in ipairs(state) do
    local covered = false
    for _, j in ipairs(adj[i]) do
      if state[j] == 1 then
        covered = true
      end
    end
    assert(covered == (s < 0))
    sum = sum + s * i
  end
  return sum
end

function M.connected_components()
  -- Synchronous minimum-label propagation with a shortcut at every round.
  local n = 1800
  local label, next_label = {}, {}
  for i = 1, n do
    label[i] = i
  end
  for round = 1, 20 do
    local changed = false
    for i = 1, n do
      local v = math.min(label[i], label[i - 12] or n, label[i + 84] or n)
      next_label[i] = label[v]
      if label[i] ~= next_label[i] then
        changed = true
      end
    end
    label, next_label = next_label, label
    if not changed then
      break
    end
  end
  local s = 0
  for i, v in ipairs(label) do
    assert(v == (i - 1) % 12 + 1)
    s = s + v * i
  end
  return s
end

return M
