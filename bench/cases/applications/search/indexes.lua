-- train
local M = {}

-- Positional postings let queries distinguish an adjacent phrase from two
-- words in different parts of the same document.
local words = {
  "river",
  "stone",
  "arch",
  "cloud",
  "lane",
  "hill",
  "pine",
  "north",
  "high",
  "lake",
  "oak",
  "city",
  "west",
  "gate",
  "cross",
  "wood",
  "green",
  "meadow",
}
local docs = {}
for id = 1, 360 do
  local line = {}
  for pos = 1, 18 do
    line[pos] = words[(id * pos * 13 + id + pos * pos + math.floor(id / 7)) % #words + 1]
  end
  docs[id] = " " .. table.concat(line, " ") .. " "
end

function M.phrase_postings()
  local index = {}
  for id, text in ipairs(docs) do
    local pos = 0
    for token in text:gmatch("%a+") do
      pos = pos + 1
      local postings = index[token]
      if not postings then
        postings = {}
        index[token] = postings
      end
      local hits = postings[id]
      if not hits then
        hits = {}
        postings[id] = hits
      end
      hits[#hits + 1] = pos
    end
  end
  local function adjacent(a, b)
    local j = 1
    for i = 1, #a do
      while b[j] and b[j] <= a[i] do
        j = j + 1
      end
      if b[j] == a[i] + 1 then
        return true
      end
    end
    return false
  end
  local sum = 0
  for q, word in ipairs(words) do
    local nextword = words[q % #words + 1]
    local left, right = index[word], index[nextword]
    local found = {}
    for id, positions in pairs(left) do
      if right[id] and adjacent(positions, right[id]) then
        found[id] = true
      end
    end
    local phrase = " " .. word .. " " .. nextword .. " "
    for id, text in ipairs(docs) do
      assert((found[id] ~= nil) == (text:find(phrase, 1, true) ~= nil))
      if found[id] then
        sum = sum + id * q
      end
    end
  end
  assert(sum > 0)
  return sum
end

-- An incrementally updated trigram index over mutable short labels. Intersect
-- candidate buckets, then verify exact substring matches to reject false hits.
function M.trigram_updates()
  local postings, labels = {}, {}
  local function index(label, id, mark)
    for pos = 1, #label - 2 do
      local key = label:sub(pos, pos + 2)
      if not postings[key] then
        postings[key] = {}
      end
      postings[key][id] = mark
    end
  end
  local function update(id, name)
    if labels[id] then
      index(labels[id], id, nil)
    end
    labels[id] = name
    index(name, id, true)
  end
  for id = 1, 480 do
    update(id, docs[id % #docs + 1]:sub(2, 22))
  end
  local sum = 0
  for round = 1, 40 do
    for j = 1, 7 do
      local id = (round * 71 + j * 61) % 480 + 1
      update(id, docs[(round + j * 29) % #docs + 1]:sub(12, 32))
    end
    local query = labels[round * 7]:sub(3, 8)
    local matches = {}
    for id in pairs(postings[query:sub(1, 3)]) do
      if postings[query:sub(-3)][id] and labels[id]:find(query, 1, true) then
        matches[id] = true
        sum = sum + round * id
      end
    end
    local hits = 0
    for id, label in ipairs(labels) do
      if label:find(query, 1, true) then
        hits = hits + 1
        assert(matches[id])
      end
    end
    assert(hits > 0)
  end
  return sum
end

-- Counts for a dimension should ignore the filter on that dimension. Reuse
-- sorted row IDs to intersect pairs without materializing the full join.
function M.facet_counts()
  local region, brand, kind = {}, {}, {}
  local rows = {}
  local function add(t, key, id)
    if not t[key] then
      t[key] = {}
    end
    local list = t[key]
    list[#list + 1] = id
  end
  for id = 1, 3000 do
    local r, b, k =
      id % 7 + 1, math.floor(id / 5) % 11 + 1, (id * 31 + math.floor(id / 11)) % 13 + 1
    rows[id] = { r, b, k }
    add(region, r, id)
    add(brand, b, id)
    add(kind, k, id)
  end
  local function counts(a, b, dimension)
    local i, j, out = 1, 1, {}
    while i <= #a and j <= #b do
      if a[i] == b[j] then
        local key = rows[a[i]][dimension]
        out[key] = (out[key] or 0) + 1
        i, j = i + 1, j + 1
      elseif a[i] < b[j] then
        i = i + 1
      else
        j = j + 1
      end
    end
    return out
  end
  local sum = 0
  for q = 1, 40 do
    local r, b, k = q % 7 + 1, q % 11 + 1, q % 13 + 1
    local byKind = counts(region[r], brand[b], 3)
    local byBrand = counts(region[r], kind[k], 2)
    local byRegion = counts(brand[b], kind[k], 1)
    assert(byKind[k] == byBrand[b] and byBrand[b] == byRegion[r])
    for i = 1, 13 do
      sum = sum + q * i * ((byKind[i] or 0) + 2 * (byBrand[i] or 0) + 3 * (byRegion[i] or 0))
    end
  end
  return sum
end

-- Distributed top-k query. Each shard forwards only its local leaders.
-- Verify the merge against a global scan with a deterministic tie break.
function M.sharded_ranking()
  local shards, items = {}, {}
  for i = 1, 8 do
    shards[i] = {}
  end
  for id = 1, 1600 do
    local bucket = shards[id % 8 + 1]
    local rec = { id = id, sales = id * 103 % 109, rating = id % 5, age = id * 67 % 43 }
    items[id] = rec
    bucket[#bucket + 1] = rec
  end
  local function higher(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.id < b.id
  end
  local function insert(best, item)
    local j = #best
    if j == 12 and not higher(item, best[j]) then
      return
    end
    if j == 12 then
      j = 11
    end
    while j > 0 and higher(item, best[j]) do
      best[j + 1] = best[j]
      j = j - 1
    end
    best[j + 1] = item
  end
  local sum = 0
  for q = 1, 10 do
    local leaders = {}
    for _, bucket in ipairs(shards) do
      local localBest = {}
      for _, item in ipairs(bucket) do
        item.score = item.sales + item.rating * q * 3 - item.age * (11 - q)
        insert(localBest, item)
      end
      for _, item in ipairs(localBest) do
        leaders[#leaders + 1] = item
      end
    end
    table.sort(leaders, higher)
    local cutoff = leaders[12]
    local better = 0
    for _, item in ipairs(items) do
      if higher(item, cutoff) then
        better = better + 1
      end
    end
    assert(better == 11)
    for i = 1, 12 do
      assert(i == 1 or higher(leaders[i - 1], leaders[i]))
      sum = sum + i * leaders[i].id
    end
  end
  return sum
end

-- Prefix suggestions with rising popularity. A leaf can overtake the best
-- suggestion at any ancestor, so promotions repair a whole path.
function M.promoted_completions()
  local root, entries = {}, {}
  local function promote(item)
    local node = root
    for i = 1, #item.name do
      local c = item.name:byte(i)
      if not node[c] then
        node[c] = {}
      end
      node = node[c]
      local best = node.best
      if
        not best
        or item.weight > best.weight
        or (item.weight == best.weight and item.name < best.name)
      then
        node.best = item
      end
    end
  end
  for i = 1, 750 do
    local item = { name = docs[i % #docs + 1]:sub(2, 14) .. i, weight = i % 101 }
    entries[i] = item
    promote(item)
  end
  local sum = 0
  for t = 1, 1200 do
    local item = entries[t * 97 % #entries + 1]
    item.weight = item.weight + t % 29 + 3
    promote(item)
    local len = t % 8 + 1
    local node = root
    for i = 1, len do
      node = node[item.name:byte(i)]
    end
    local best = node.best
    assert(best.weight >= item.weight)
    if t % 47 == 0 then
      local prefix = item.name:sub(1, len)
      for _, other in ipairs(entries) do
        if other.name:sub(1, len) == prefix then
          assert(
            other.weight < best.weight or (other.weight == best.weight and other.name >= best.name)
          )
        end
      end
    end
    sum = sum + best.weight * len
  end
  return sum
end
return M
