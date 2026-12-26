-- train
local M = {}
local function expression(d, n)
  if d == 0 then
    return { op = "value", v = n % 17 }
  end
  return { op = d % 2 == 0 and "add" or "sub", left = expression(d - 1, n * 2), right = expression(
    d - 1,
    n * 2 + 1
  ) }
end
local tree = expression(9, 1)
function M.ast_walk()
  local function eval(node)
    if node.op == "value" then
      return node.v
    end
    local l, r = eval(node.left), eval(node.right)
    if node.op == "add" then
      return l + r
    end
    return l - r
  end
  local n = 0
  for i = 1, 60 do
    n = n + eval(tree) * i
  end
  return n
end
function M.visitor()
  local visit = {}
  function visit.value(n)
    return n.v
  end
  local function eval(n)
    return visit[n.op](n)
  end
  function visit.add(n)
    return eval(n.left) + eval(n.right)
  end
  function visit.sub(n)
    return eval(n.left) - eval(n.right)
  end
  local n = 0
  for i = 1, 60 do
    n = n + eval(tree) * i
  end
  return n
end
function M.compile_closures()
  local function emit(n)
    if n.op == "value" then
      return function()
        return n.v
      end
    end
    local a, b = emit(n.left), emit(n.right)
    if n.op == "add" then
      return function()
        return a() + b()
      end
    end
    return function()
      return a() - b()
    end
  end
  local f = emit(tree)
  local n = 0
  for i = 1, 60 do
    n = n + f() * i
  end
  return n
end
function M.source_codegen()
  local function emit(n)
    if n.op == "value" then
      return tostring(n.v)
    end
    return "(" .. emit(n.left) .. (n.op == "add" and "+" or "-") .. emit(n.right) .. ")"
  end
  local f = assert((loadstring or load)("return " .. emit(tree)))
  local n = 0
  for i = 1, 60 do
    n = n + f() * i
  end
  return n
end
return M
