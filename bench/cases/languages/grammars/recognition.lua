-- evaluation
local M = {}

-- Viterbi decoding of a synthetic token sequence. Integer penalties allow a
-- separate backwards cost calculation to verify the reconstructed tag path.
function M.sequence_tagging()
  local obs, transition, emit = {}, {}, {}
  for i = 1, 520 do
    obs[i] = 1 + (i * 53 + math.floor(i / 7)) % 23
  end
  for tag = 1, 7 do
    transition[tag], emit[tag] = {}, {}
    for j = 1, 7 do
      transition[tag][j] = (tag * 13 + j * 17 + tag * j) % 19
    end
    for k = 1, 23 do
      emit[tag][k] = (tag * 11 + k * 7 + tag * k) % 29
    end
  end
  local back, prev = {}, {}
  for tag = 1, 7 do
    prev[tag] = emit[tag][obs[1]]
  end
  for pos = 2, #obs do
    local row, links = {}, {}
    for tag = 1, 7 do
      local cost, parent = math.huge, nil
      for source = 1, 7 do
        local v = prev[source] + transition[source][tag]
        if v < cost then
          cost, parent = v, source
        end
      end
      row[tag] = cost + emit[tag][obs[pos]]
      links[tag] = parent
    end
    back[pos] = links
    prev = row
  end
  local best, last = math.huge, nil
  for tag, cost in ipairs(prev) do
    if cost < best then
      best, last = cost, tag
    end
  end
  local sum, check = 0, 0
  for pos = #obs, 1, -1 do
    check = check + emit[last][obs[pos]]
    sum = sum + last * pos
    if pos > 1 then
      local src = back[pos][last]
      check = check + transition[src][last]
      last = src
    end
  end
  assert(check == best)
  local cost = {}
  for tag = 1, 7 do
    cost[tag] = emit[tag][obs[#obs]]
  end
  for pos = #obs - 1, 1, -1 do
    local earlier = {}
    for src = 1, 7 do
      local mincost = math.huge
      for dest = 1, 7 do
        mincost = math.min(mincost, cost[dest] + transition[src][dest])
      end
      earlier[src] = mincost + emit[src][obs[pos]]
    end
    cost = earlier
  end
  local minimum = math.huge
  for _, v in ipairs(cost) do
    minimum = math.min(minimum, v)
  end
  assert(minimum == best)
  return sum + best
end

-- Count parse trees of an ambiguous concatenation grammar S -> S S | a.
-- Length n has Catalan(n - 1) trees. Unrank a few, checking the yield and
-- independently recovering each tree's position in split-major order.
function M.parse_forest()
  local n = 17
  local spans = {}
  for i = 1, n do
    spans[i] = { [i] = 1 }
  end
  for length = 2, n do
    for i = 1, n - length + 1 do
      local j = i + length - 1
      local count = 0
      for split = i, j - 1 do
        count = count + spans[i][split] * spans[split + 1][j]
      end
      spans[i][j] = count
    end
  end
  local function unrank(i, j, k)
    if i == j then
      assert(k == 0)
      return i
    end
    for s = i, j - 1 do
      local width = spans[s + 1][j]
      local size = spans[i][s] * width
      if k < size then
        return { unrank(i, s, math.floor(k / width)), unrank(s + 1, j, k % width) }
      end
      k = k - size
    end
    error("invalid derivation index")
  end
  local function rank(tree, i)
    if type(tree) == "number" then
      assert(tree == i)
      return 0, i
    end
    local left, s = rank(tree[1], i)
    local right, j = rank(tree[2], s + 1)
    local k = left * spans[s + 1][j] + right
    for b = i, s - 1 do
      k = k + spans[i][b] * spans[b + 1][j]
    end
    return k, j
  end
  local count = spans[1][n]
  assert(count == 35357670)
  local sum = 0
  for i = 1, 280 do
    local k = i * 987491 % count
    local tree = unrank(1, n, k)
    local check, last = rank(tree, 1)
    assert(check == k and last == n)
    local height = 0
    while type(tree) == "table" do
      height = height + 1
      tree = tree[2]
    end
    sum = sum + i * height
  end
  return sum
end

-- Weighted dictionary segmentation over a lattice. A forward pass retains
-- each best predecessor. A backward pass using raw substrings verifies cost.
local lexicon = {
  "an",
  "ant",
  "a",
  "and",
  "ants",
  "tan",
  "t",
  "s",
  "n",
  "d",
  "stand",
  "sand",
  "at",
  "sad",
  "tand",
  "ad",
}
local costs, trie = {}, {}
for i, token in ipairs(lexicon) do
  costs[token] = 1 + i * 7 % 13
  local node = trie
  for j = 1, #token do
    local k = token:byte(j)
    node[k] = node[k] or {}
    node = node[k]
  end
  node.token = token
end
function M.word_lattice()
  local input = string.rep("antsandstandtansad", 140)
  local score, parent = { [0] = 0 }, {}
  for i = 1, #input do
    local node = trie
    for j = i, #input do
      node = node[input:byte(j)]
      if not node then
        break
      end
      if node.token then
        local price = score[i - 1] + costs[node.token]
        if not score[j] or score[j] > price then
          score[j], parent[j] = price, i - 1
        end
      end
    end
  end
  local reverse = { [#input + 1] = 0 }
  for i = #input, 1, -1 do
    local best = math.huge
    for j = i, math.min(#input, i + 4) do
      local price = costs[input:sub(i, j)]
      if price then
        best = math.min(best, price + reverse[j + 1])
      end
    end
    reverse[i] = best
  end
  local pos, total, segments = #input, 0, 0
  while pos > 0 do
    local prev = parent[pos]
    total = total + costs[input:sub(prev + 1, pos)]
    segments = segments + 1
    pos = prev
  end
  assert(total == score[#input] and total == reverse[1])
  return total * 10000 + segments
end
return M
