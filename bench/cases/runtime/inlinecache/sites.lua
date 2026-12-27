-- holdout
-- train: builtin_identity negative_lookup write_through
-- Exercise changes in the lookup path while keeping the access site fixed.
local M = {}
local size = 16384

function M.shape_fanout()
  local rows = {}
  for i = 1, 32 do
    local t = {}
    for j = 1, i do
      t["k" .. j] = i + j
    end
    t.value = i
    rows[i] = t
  end
  local sum = 0
  for _, width in ipairs({ 1, 2, 4, 8, 16, 32, 1, 4 }) do
    local s = 0
    for j = 1, 4096 do
      local x = rows[j * 23 % width + 1]
      s = s + x.value
    end
    assert(s == 2048 * (width + 1))
    sum = sum + s
  end
  return sum
end

function M.negative_lookup()
  local root = {}
  local child = setmetatable({}, { __index = root })
  local t = setmetatable({}, { __index = child })
  local sum = 0
  for round = 1, 48 do
    local phase = round % 4
    root.tag = phase == 0 and round or nil
    child.tag = nil
    if phase == 1 then
      child.tag = false
    end
    t.tag = phase == 2 and round * 2 or nil
    local score = 0
    for j = 1, 512 do
      local v = t.tag
      if v == nil then
        score = score + 1
      elseif v == false then
        score = score - 1
      else
        score = score + v
      end
    end
    local expected = ({ [0] = round, -1, round * 2, 1 })[phase]
    assert(score == 512 * expected)
    sum = sum + score
  end
  return sum
end

function M.write_through()
  local sink = {}
  local t = setmetatable({}, { __newindex = sink })
  local sum = 0
  for i = 1, size do
    if i % 32 == 1 then
      rawset(t, "x", 0)
    end
    if i % 32 == 17 then
      t.x = nil
    end
    t.x = i
    if i % 32 == 16 then
      assert(rawget(t, "x") == i)
    elseif i % 32 == 0 then
      assert(rawget(t, "x") == nil and sink.x == i)
    end
    sum = sum + (t.x or -sink.x)
  end
  assert(sum == -131072)
  return sum
end

function M.builtin_identity()
  -- Switch between fast functions of the same arity and a Lua replacement.
  local funcs = {
    math.floor,
    math.ceil,
    function(x)
      return x * 4
    end,
    math.abs,
  }
  local s = 0
  for block = 1, 32 do
    local f = funcs[block % 4 + 1]
    local v = 0
    for i = 1, 512 do
      v = v + f(-i - 0.25)
    end
    local q = 512 * 513 / 2
    local wanted = { -q - 512, -q, -4 * q - 512, q + 128 }
    assert(v == wanted[block % 4 + 1])
    s = s + v
  end
  return math.floor(s)
end

function M.callee_environment()
  local function bind(scale, offset)
    return function(x)
      return scale * x + offset
    end, function(v)
      offset = v
    end
  end
  local run, adjust = {}, {}
  for i = 1, 64 do
    run[i], adjust[i] = bind(i, 0)
  end
  local sum = 0
  for round = 1, 256 do
    local k = round * 3 % 64 + 1
    adjust[k](round)
    local part = 0
    for i = 1, 64 do
      part = part + run[i](i)
    end
    local n = math.min(64, round)
    assert(part == 89440 + n * (2 * round - n + 1) / 2)
    sum = sum + part
  end
  return sum
end

function M.operator_precedence()
  local left = {}
  local right = {
    __add = function(a, b)
      return a.n - b.n
    end,
  }
  local plus = function(a, b)
    return a.n + b.n
  end
  local a, b = setmetatable({ n = 0 }, left), setmetatable({ n = 2 }, right)
  local sum = 0
  for i = 1, size do
    if i % 256 == 1 then
      left.__add = plus
    elseif i % 256 == 129 then
      left.__add = nil
    end
    a.n = i
    sum = sum + (a + b)
  end
  assert(sum == size * (size + 1) / 2)
  return sum
end

function M.index_kind()
  local methods = { scale = 1 }
  local mt = { __index = methods }
  local object = setmetatable({ rate = 3 }, mt)
  local function index(self, key)
    if key == "scale" then
      return self.rate
    end
  end
  local s = 0
  for i = 1, size do
    if i % 512 == 1 then
      mt.__index = methods
    elseif i % 512 == 257 then
      mt.__index = index
    end
    s = s + object.scale * i
  end
  assert(s == size * (size + 1) + size * 128)
  return s
end

function M.prototype_reparent()
  local a, b = { x = 7 }, { x = 13 }
  local parent = setmetatable({}, { __index = a })
  local mt = { __index = parent }
  local children = {}
  for i = 1, 32 do
    children[i] = setmetatable({ id = i }, mt)
  end
  local total = 0
  for block = 1, 64 do
    setmetatable(parent, { __index = block % 3 == 0 and b or a })
    local s = 0
    for i = 1, 512 do
      local v = children[i % 32 + 1]
      s = s + v.id * v.x
    end
    assert(s == 8448 * (block % 3 == 0 and 13 or 7))
    total = total + s
  end
  return total
end

function M.library_shadow()
  -- Change a single inherited binding through regular table writes.
  local ops = setmetatable({}, { __index = string })
  local upper = function(s)
    return s:reverse()
  end
  local sum = 0
  for block = 1, 24 do
    ops.upper = block % 2 == 0 and upper or nil
    local last
    for j = 1, 400 do
      last = ops.upper("e" .. j .. "u")
      sum = sum + last:byte(1) + last:byte(3)
    end
    assert(last == (block % 2 == 0 and "u004e" or "E400U"))
  end
  return sum
end
return M
