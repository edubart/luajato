-- evaluation
local M = {}

-- A keyed list view. Reconciliation should retain the widgets and private
-- state of visible rows through insertion, sorting, moves and property edits.
function M.keyed_reconcile()
  local current, issued, removed = {}, 0, 0
  local function widget(item)
    issued = issued + 1
    return { key = item.key, label = item.label, revision = item.revision, id = issued, clicks = 0 }
  end
  local function update(model)
    local by_key = {}
    for _, w in ipairs(current) do
      by_key[w.key] = w
    end
    local next_view = {}
    for i, row in ipairs(model) do
      local w = by_key[row.key]
      if w then
        by_key[row.key] = nil
        if w.revision ~= row.revision then
          w.revision = row.revision
          w.label = row.label
        end
      else
        w = widget(row)
      end
      next_view[i] = w
    end
    for _, w in pairs(by_key) do
      w.disposed = true
      removed = removed + 1
    end
    current = next_view
  end
  local items = {}
  for i = 1, 180 do
    items[i] = { key = i, revision = 0, label = "pane " .. i }
  end
  local sum = 0
  for frame = 1, 90 do
    local changed = items[frame * 37 % 180 + 1]
    changed.revision = frame
    changed.label = "edited " .. frame
    local model = {}
    for i = 1, #items do
      local k = (i + frame * 7 - 1) % 180 + 1
      if (k + frame) % 11 ~= 0 then
        model[#model + 1] = items[k]
      end
    end
    local old = current[1]
    if old then
      old.clicks = old.clicks + 1
    end
    update(model)
    assert(issued - removed == #current and #current == #model)
    local found = false
    for i, w in ipairs(current) do
      assert(not w.disposed and w.key == model[i].key and w.label == model[i].label)
      if old and old.key == w.key then
        found = true
        assert(old == w and w.clicks >= 1)
      end
      sum = sum + w.id * (w.clicks + 1)
    end
    if old then
      assert(found ~= not not old.disposed)
    end
  end
  assert(removed > 0)
  return sum
end

-- Resolve a small stylesheet over a panel tree. Rules may require an ancestor
-- class or a local state. Higher specificity wins, with later source order
-- breaking ties. Other nodes inherit the computed property.
function M.style_cascade()
  local types = { "panel", "label", "button", "input", "menu" }
  local rules, by_tag = {}, {}
  for i = 1, 55 do
    local tag = types[i % 5 + 1]
    local ancestor = i % 4 == 0 and i % 7 + 1 or nil
    local state = i % 3 == 0 and i % 2 + 1 or nil
    local rule = {
      tag = tag,
      ancestor = ancestor,
      state = state,
      color = i,
      rank = i + (ancestor and 100 or 0) + (state and 100 or 0),
    }
    rules[i] = rule
    if not by_tag[tag] then
      by_tag[tag] = {}
    end
    local group = by_tag[tag]
    group[#group + 1] = rule
  end
  local function matches(node, rule)
    if rule.state and rule.state ~= node.state then
      return false
    end
    if rule.ancestor then
      local parent = node.parent
      while parent and parent.class ~= rule.ancestor do
        parent = parent.parent
      end
      if not parent then
        return false
      end
    end
    return true
  end
  local nodes = {}
  for i = 1, 440 do
    nodes[i] = {
      tag = i % 11 == 0 and "text" or types[i % 5 + 1],
      class = i % 7 + 1,
      parent = nodes[math.floor(i / 2)],
      state = i % 2 + 1,
    }
  end
  local sum = 0
  for frame = 1, 9 do
    nodes[frame].class = frame * 5 % 7 + 1
    for i, node in ipairs(nodes) do
      if (i + frame) % 8 == 0 then
        node.state = 3 - node.state
      end
      local best
      local group = by_tag[node.tag]
      if group then
        for _, rule in ipairs(group) do
          if (not best or best.rank < rule.rank) and matches(node, rule) then
            best = rule
          end
        end
      end
      node.color = best and best.color or node.parent.color
      if i % 17 == 0 then
        local rank, expected = 0, node.parent.color
        for _, rule in ipairs(rules) do
          if rule.tag == node.tag and matches(node, rule) and rule.rank > rank then
            rank, expected = rule.rank, rule.color
          end
        end
        assert(node.color == expected)
      end
      sum = sum + i * node.color
    end
  end
  return sum
end

-- Foldable outline with selective cache invalidation. Scroll directly to a
-- visible rank by skipping off-screen subtrees, then compare with a full walk.
function M.outline_view()
  local nodes = {}
  for i = 1, 1200 do
    local parent = nodes[math.floor((i + 1) / 3)]
    local node = { id = i, parent = parent, children = {} }
    nodes[i] = node
    if parent then
      parent.children[#parent.children + 1] = node
    end
  end
  local function count(node)
    if not node.size then
      local n = 1
      if not node.folded then
        for _, c in ipairs(node.children) do
          n = n + count(c)
        end
      end
      node.size = n
    end
    return node.size
  end
  local function lookup(node, rank)
    if rank == 1 then
      return node.id
    end
    rank = rank - 1
    for _, c in ipairs(node.children) do
      local n = count(c)
      if rank <= n then
        return lookup(c, rank)
      end
      rank = rank - n
    end
    error("visible rank out of range")
  end
  local sum = 0
  for t = 1, 140 do
    local node = nodes[t * 79 % 370 + 9]
    node.folded = not node.folded
    while node do
      node.size = nil
      node = node.parent
    end
    local n = count(nodes[1])
    local start = t * 131 % (n - 16) + 1
    local reference = {}
    if t % 10 == 0 then
      local function visit(r)
        reference[#reference + 1] = r.id
        if not r.folded then
          for _, c in ipairs(r.children) do
            visit(c)
          end
        end
      end
      visit(nodes[1])
      assert(#reference == n)
    end
    for k = start, start + 15 do
      local id = lookup(nodes[1], k)
      if #reference > 0 then
        assert(id == reference[k])
      end
      sum = sum + id * k
    end
  end
  return sum
end
return M
