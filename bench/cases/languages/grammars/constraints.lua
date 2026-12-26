-- evaluation
local M = {}

-- Type variables link to other variables or constructed types. Reject attempts
-- to form cyclic types, then pretty-print fully resolved signatures.
function M.type_unification()
  local function arrow(a, b)
    return { kind = "arrow", a = a, b = b }
  end
  local function resolve(t)
    if type(t) == "table" and t.link then
      t.link = resolve(t.link)
      return t.link
    end
    return t
  end
  local function occurs(variable, t)
    t = resolve(t)
    if variable == t then
      return true
    end
    if type(t) ~= "table" or not t.kind then
      return false
    end
    return occurs(variable, t.a) or occurs(variable, t.b)
  end
  local function unify(a, b)
    a, b = resolve(a), resolve(b)
    if a == b then
      return true
    end
    if type(a) == "table" and not a.kind then
      if occurs(a, b) then
        return false
      end
      a.link = b
      return true
    end
    if type(b) == "table" and not b.kind then
      return unify(b, a)
    end
    if type(a) ~= "table" or type(b) ~= "table" or a.kind ~= b.kind then
      return false
    end
    return unify(a.a, b.a) and unify(a.b, b.b)
  end
  local function show(t)
    t = resolve(t)
    if type(t) == "string" then
      return t
    end
    return "(" .. show(t.a) .. " -> " .. show(t.b) .. ")"
  end
  local sum = 0
  for i = 1, 540 do
    local a, b, c, x, y = {}, {}, {}, {}, {}
    local compose = arrow(arrow(b, c), arrow(arrow(a, b), arrow(a, c)))
    local first = i % 2 == 0 and "number" or "text"
    assert(unify(compose, arrow(arrow("bool", "text"), x)))
    assert(unify(x, arrow(arrow(first, "bool"), y)))
    local result = show(y)
    assert(result == "(" .. first .. " -> text)")
    assert(not unify(b, "number"))
    local u, v = {}, {}
    assert(unify(u, v))
    assert(not unify(v, arrow(u, "bool")))
    sum = sum + i * #result
  end
  return sum
end

-- Semi-naive evaluation of a transitive rule over parent facts. Only newly
-- derived facts should generate work in the next round.
function M.ancestor_rules()
  local parent, known, delta = {}, {}, {}
  for child = 2, 1050 do
    local p = math.floor(child / 2)
    parent[child] = p
    known[child] = { [p] = true }
    delta[#delta + 1] = { child, p }
  end
  local rounds, sum = 0, 0
  while #delta > 0 do
    rounds = rounds + 1
    local next_delta = {}
    for _, fact in ipairs(delta) do
      local child, ancestor = fact[1], fact[2]
      local p = parent[ancestor]
      if p and not known[child][p] then
        known[child][p] = true
        next_delta[#next_delta + 1] = { child, p }
      end
      sum = sum + rounds * child * ancestor
    end
    delta = next_delta
  end
  for child = 2, 1050 do
    local p = child
    local count = 0
    while p > 1 do
      p = math.floor(p / 2)
      assert(known[child][p])
      count = count + 1
    end
    for _ in pairs(known[child]) do
      count = count - 1
    end
    assert(count == 0)
  end
  assert(rounds == 10)
  return sum
end

-- Expand a regular tree grammar into a streaming event sequence. Each rule
-- writes a paired tag with a position and a run length known only on close.
function M.nested_records()
  local grammar = {
    chapter = { "section", "section", "aside" },
    section = { "para", "aside", "para" },
    aside = { "ref", "note" },
    para = { "text", "ref", "text" },
  }
  local open, records = {}, {}
  local function emit(tag, depth)
    local start = #records + 1
    local record = { tag = tag, depth = depth }
    records[start] = record
    local children = grammar[tag]
    if children then
      for _, child in ipairs(children) do
        emit(child, depth + 1)
      end
    end
    record.size = #records - start + 1
  end
  for i = 1, 115 do
    emit("chapter", 1)
  end
  local sum = 0
  for i, rec in ipairs(records) do
    while #open > 0 and open[#open].stop < i do
      local closed = table.remove(open)
      assert(closed.count == #grammar[closed.tag])
    end
    assert(rec.depth == #open + 1)
    if #open > 0 then
      local parent = open[#open]
      parent.count = parent.count + 1
      assert(grammar[parent.tag][parent.count] == rec.tag)
      assert(i + rec.size - 1 <= parent.stop)
    else
      assert(rec.tag == "chapter")
    end
    if grammar[rec.tag] then
      open[#open + 1] = { tag = rec.tag, count = 0, stop = i + rec.size - 1 }
    else
      assert(rec.size == 1)
    end
    sum = sum + i * rec.size * #rec.tag
  end
  for _, pending in ipairs(open) do
    assert(pending.stop == #records and pending.count == #grammar[pending.tag])
  end
  return sum
end
return M
