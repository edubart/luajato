-- holdout
local M = {}

-- Recognizer with prediction, scanning and completion. The grammar admits
-- multiple parses of sums, and left recursion requires chart deduplication.
local grammar =
  { { "start", "expr" }, { "expr", "expr", "+", "expr" }, { "expr", "(", "expr", ")" }, {
    "expr",
    "n",
  } }
local rules = { start = { 1 }, expr = { 2, 3, 4 } }
local function recognize(text)
  local chart = {}
  for i = 1, #text + 1 do
    chart[i] = { seen = {} }
  end
  local function add(i, prod, dot, origin)
    local col = chart[i]
    local key = (origin * 8 + prod) * 8 + dot
    if not col.seen[key] then
      col[#col + 1] = { prod, dot, origin }
      col.seen[key] = true
    end
  end
  add(1, 1, 2, 1)
  for i, col in ipairs(chart) do
    for _, entry in ipairs(col) do
      local prod, dot, origin = entry[1], entry[2], entry[3]
      local sym = grammar[prod][dot]
      if not sym then
        for _, item in ipairs(chart[origin]) do
          if grammar[item[1]][item[2]] == grammar[prod][1] then
            add(i, item[1], item[2] + 1, item[3])
          end
        end
      elseif rules[sym] then
        for _, p in ipairs(rules[sym]) do
          add(i, p, 2, i)
        end
      elseif text:sub(i, i) == sym then
        add(i + 1, prod, dot + 1, origin)
      end
    end
  end
  local last = chart[#chart]
  for _, item in ipairs(last) do
    if item[1] == 1 and item[2] == 3 then
      return true, #last
    end
  end
  return false, #last
end
function M.earley()
  local total = 0
  for n = 3, 13 do
    local text = ("n+"):rep(n) .. "(n+n)"
    local ok, count = recognize(text)
    assert(ok and not recognize(text .. "+"))
    total = total + count
  end
  return total
end

-- Boyer-style Boolean rewriting into an if-then-else basis, followed by
-- tautology checking under every Boolean assignment.
local function rewrite(term)
  if type(term) ~= "table" then
    return term
  end
  local a, b = rewrite(term[2]), rewrite(term[3])
  local op = term[1]
  if op == "and" then
    return { a, b, false }
  end
  if op == "or" then
    return { a, true, b }
  end
  if op == "implies" then
    return { a, b, true }
  end
  assert(op == "iff")
  return { a, b, { b, false, true } }
end
local function evaluate(node, env)
  if type(node) == "boolean" then
    return node
  end
  if type(node) == "string" then
    return env[node]
  end
  if evaluate(node[1], env) then
    return evaluate(node[2], env)
  end
  return evaluate(node[3], env)
end
function M.boyer()
  local a, b = "x1", "x1"
  for i = 2, 10 do
    local atom = "x" .. i
    a = { "and", a, atom }
    b = { "and", atom, b }
  end
  local expr = rewrite({ "iff", { "implies", a, "x11" }, { "or", "x11", { "implies", b, false } } })
  local env = {}
  local function visit(level)
    if level == 0 then
      assert(evaluate(expr, env))
      return 1
    end
    local key = "x" .. level
    env[key] = false
    local n = visit(level - 1)
    env[key] = true
    return n + visit(level - 1)
  end
  local count = visit(11)
  env.x11 = false
  assert(not evaluate(rewrite({ "implies", a, "x11" }), env))
  return count
end

local ops = {
  add = function(x, y)
    return x + y
  end,
  mul = function(x, y)
    return x * y
  end,
}
local function specialize(node, env)
  if type(node) == "string" then
    return env[node] or node
  end
  if type(node) == "number" then
    return node
  end
  local a, b = specialize(node[2], env), specialize(node[3], env)
  if type(a) == "number" and type(b) == "number" then
    return ops[node[1]](a, b)
  end
  if node[1] == "mul" and (a == 0 or b == 0) then
    return 0
  end
  if node[1] == "add" and b == 0 then
    return a
  end
  return { node[1], a, b }
end
function M.partial_evaluation()
  local expr = "x"
  for i = 1, 12 do
    expr = { "add", { "mul", expr, "a" }, { "mul", { "add", "b", i }, "c" } }
  end
  local result = 0
  for i = 1, 80 do
    local env = { a = i % 3, b = i % 7, c = i % 11 }
    local part = specialize(expr, env)
    for x = 1, 20 do
      local answer = x
      for k = 1, 12 do
        answer = answer * env.a + (env.b + k) * env.c
      end
      local value = specialize(part, { x = x })
      assert(value == answer)
      result = result + value
    end
  end
  return result
end

function M.maze()
  -- Randomized depth-first maze. Check the generated tree from the far corner.
  local n = 34
  local walls, seen, stack = {}, { [1] = true }, { 1 }
  local seed = 71
  for i = 1, n * n do
    walls[i] = {}
  end
  while #stack > 0 do
    local here = stack[#stack]
    local adjacent = {}
    if here % n ~= 0 and not seen[here + 1] then
      adjacent[#adjacent + 1] = here + 1
    end
    if here % n ~= 1 and not seen[here - 1] then
      adjacent[#adjacent + 1] = here - 1
    end
    if here > n and not seen[here - n] then
      adjacent[#adjacent + 1] = here - n
    end
    if here <= n * (n - 1) and not seen[here + n] then
      adjacent[#adjacent + 1] = here + n
    end
    if #adjacent == 0 then
      stack[#stack] = nil
    else
      seed = seed * 16807 % 2147483647
      local next_cell = adjacent[(seed % #adjacent) + 1]
      local a, b = walls[here], walls[next_cell]
      a[#a + 1], b[#b + 1] = next_cell, here
      stack[#stack + 1], seen[next_cell] = next_cell, true
    end
  end
  local q, d = { n * n }, { [n * n] = 0 }
  local edges, sum = 0, 0
  for _, u in ipairs(q) do
    for _, v in ipairs(walls[u]) do
      edges = edges + 1
      if not d[v] then
        d[v] = d[u] + 1
        q[#q + 1] = v
        sum = sum + d[v] * v
      end
    end
  end
  assert(#q == n * n and edges == 2 * (n * n - 1))
  return sum
end
return M
