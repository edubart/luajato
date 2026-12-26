-- evaluation
local M = {}

-- Multiline comments carry lexer state across line boundaries. Re-highlight
-- only through the first line whose exit state is unchanged after each edit.
function M.incremental_lexing()
  local lines, states, styles = {}, {}, {}
  local function lex(s, comment)
    local i, tokens = 1, {}
    while i <= #s do
      if comment then
        local close = s:find("*/", i, true)
        if not close then
          tokens[#tokens + 1] = "comment"
          break
        end
        tokens[#tokens + 1] = "end"
        i, comment = close + 2, false
      elseif s:sub(i, i + 1) == "/*" then
        tokens[#tokens + 1] = "start"
        i, comment = i + 2, true
      else
        local _, last = s:find("^[%a_][%w_]*", i)
        if last then
          tokens[#tokens + 1] = s:sub(i, last)
          i = last + 1
        else
          i = i + 1
        end
      end
    end
    return comment, table.concat(tokens, " ")
  end
  states[0] = false
  for i = 1, 350 do
    lines[i] = "int value_" .. i .. " = item + " .. i .. ";"
    if i % 13 == 0 then
      lines[i] = "/* section"
    end
    if i % 13 == 3 then
      lines[i] = "end */"
    end
    states[i], styles[i] = lex(lines[i], states[i - 1])
  end
  local sum, visited = 0, 0
  for edit = 1, 200 do
    local first = edit * 43 % 350 + 1
    lines[first] = edit % 2 == 0 and "/* edit " .. edit or "*/ return answer;"
    for i = first, #lines do
      local old = states[i]
      states[i], styles[i] = lex(lines[i], states[i - 1])
      visited = visited + 1
      sum = sum + i * #styles[i]
      if old == states[i] then
        break
      end
    end
    if edit % 40 == 0 then
      local comment = false
      for i, line in ipairs(lines) do
        local state, style = lex(line, comment)
        assert(states[i] == state and styles[i] == style)
        comment = state
      end
    end
  end
  assert(visited > 200 and visited < 200 * 350)
  return sum
end

-- Two replicas insert and remove items at the same anchors. Incoming edits can
-- precede their parents. Queue missing dependencies, then impose sibling order.
function M.replica_merge()
  local edits = {}
  for i = 1, 840 do
    local after = math.floor((i - 1) / 4)
    edits[#edits + 1] = { id = i, after = after, text = string.char(65 + i % 26) }
    if i % 5 == 0 then
      edits[#edits + 1] = { remove = i }
    end
  end
  local function replay(start, step, finish)
    local nodes = { [0] = { children = {} } }
    local waiting, deleted = {}, {}
    local function apply(edit)
      if edit.remove then
        deleted[edit.remove] = true
        return
      end
      if nodes[edit.id] then
        return
      end
      local parent = nodes[edit.after]
      if not parent then
        local list = waiting[edit.after] or {}
        list[#list + 1] = edit
        waiting[edit.after] = list
        return
      end
      local item = { id = edit.id, text = edit.text, children = {} }
      nodes[item.id] = item
      local siblings = parent.children
      local pos = #siblings + 1
      while pos > 1 and siblings[pos - 1].id > item.id do
        pos = pos - 1
      end
      table.insert(siblings, pos, item)
      local pending = waiting[item.id]
      if pending then
        waiting[item.id] = nil
        for _, child in ipairs(pending) do
          apply(child)
        end
      end
    end
    for i = start, finish, step do
      apply(edits[i])
    end
    assert(next(waiting) == nil)
    local out = {}
    local function walk(node)
      for _, child in ipairs(node.children) do
        if not deleted[child.id] then
          out[#out + 1] = child.text
        end
        walk(child)
      end
    end
    walk(nodes[0])
    return table.concat(out)
  end
  local a, b = replay(1, 1, #edits), replay(#edits, -1, 1)
  assert(a == b and #a == 672)
  return a
end

-- Select compatible plugin major versions by depth-first search. A shared
-- dependency can force an earlier choice to be withdrawn. Include both
-- satisfiable projects and projects with irreconcilable version constraints.
function M.plugin_resolution()
  local registry = {}
  for name = 1, 18 do
    local versions = {}
    registry[name] = versions
    for version = 1, 4 do
      local deps = {}
      if name < 18 then
        deps[1] = { name + 1, version, version }
      end
      if name <= 14 then
        deps[2] = { name + 4, math.max(1, version - 1), math.min(4, version + 1) }
      end
      versions[version] = deps
    end
  end
  local rollbacks = 0
  local function solve(lo, hi)
    local selected = {}
    local pending = { { 18, lo, hi }, { 1, 1, 4 } }
    local function search()
      local rule = table.remove(pending)
      if not rule then
        return true
      end
      local name, lower, upper = rule[1], rule[2], rule[3]
      local chosen = selected[name]
      if chosen then
        if lower <= chosen and chosen <= upper and search() then
          return true
        end
      else
        local mark = #pending
        for v = upper, lower, -1 do
          selected[name] = v
          local deps = registry[name][v]
          for j = #deps, 1, -1 do
            pending[#pending + 1] = deps[j]
          end
          if search() then
            return true
          end
          while #pending > mark do
            pending[#pending] = nil
          end
          selected[name] = nil
          rollbacks = rollbacks + 1
        end
      end
      pending[#pending + 1] = rule
      return false
    end
    return search(), selected
  end
  local sum = 0
  for i = 1, 150 do
    local hi = i % 5 + 1
    local lo = math.max(1, hi - 1)
    if i % 5 == 4 then
      lo = 5
    end
    local ok, selected = solve(lo, hi)
    if lo > 4 then
      assert(not ok and next(selected) == nil)
    else
      assert(ok and selected[18] == hi)
      for k = 1, 18 do
        assert(selected[k] == hi)
        sum = sum + i * k * selected[k]
      end
    end
  end
  assert(rollbacks > 0)
  return sum + rollbacks
end
return M
