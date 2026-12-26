-- train
local M = {}
local function index(t, k)
  return t.storage[k]
end
local function point(x, y)
  return { x = x, y = y }
end
function M.prototype()
  local proto = { x = 3, y = 4 }
  local p = setmetatable({}, { __index = proto })
  local s = 0
  for i = 1, 60000 do
    s = s + p.x * i - p.y
  end
  return s
end
function M.deep_parent()
  local p = point(5, 7)
  for i = 1, 9 do
    p = setmetatable({}, { __index = p })
  end
  local s = 0
  for i = 1, 20000 do
    s = s + p.x * i - p.y
  end
  return s
end
function M.proxy()
  local p = setmetatable({ storage = point(2, 3) }, {
    __index = index,
    __newindex = function(t, k, v)
      t.storage[k] = v
    end,
  })
  for i = 1, 12000 do
    p.x = p.x + p.y + i
  end
  return p.x
end
function M.lazy_fields()
  local t = setmetatable({}, {
    __index = function(a, k)
      local x = k * k
      rawset(a, k, x)
      return x
    end,
  })
  local s = 0
  for i = 1, 40000 do
    s = s + t[i % 5000]
  end
  return s
end
function M.read_only()
  local p = setmetatable({}, {
    __index = point(2, 5),
    __newindex = function()
      error("sealed", 0)
    end,
  })
  local function put()
    p.x = 1
  end
  local s = 0
  for i = 1, 4000 do
    if not pcall(put) then
      s = s + p.x
    end
  end
  return s
end
function M.callable()
  local f = setmetatable({ a = 17 }, {
    __call = function(t, x)
      return t.a * x + 1
    end,
  })
  local s = 0
  for i = 1, 30000 do
    s = s + f(i)
  end
  return s
end
function M.vector_add()
  local meta = {}
  function meta.__add(a, b)
    return setmetatable(point(a.x + b.x, a.y + b.y), meta)
  end
  local p = setmetatable(point(0, 0), meta)
  for i = 1, 7000 do
    p = p + point(i, i % 91)
  end
  return p.x - p.y
end
function M.reverse_operator()
  local t = setmetatable({ v = 5 }, {
    __mul = function(a, b)
      return a * b.v
    end,
  })
  local s = 0
  for i = 1, 30000 do
    s = s + i * t
  end
  return s
end
function M.comparator()
  local mt = {
    __lt = function(a, b)
      return a.x < b.x
    end,
  }
  local a = {}
  for i = 1, 2000 do
    a[i] = setmetatable(point(i * 47 % 2039, i), mt)
  end
  table.sort(a)
  local s = 0
  for i, p in ipairs(a) do
    s = s + i * p.y
  end
  return s
end
function M.equality()
  local mt = {
    __eq = function(a, b)
      return a.x == b.x and a.y == b.y
    end,
  }
  local a, b = setmetatable(point(5, 7), mt), setmetatable(point(5, 0), mt)
  local s = 0
  for i = 1, 30000 do
    b.y = i % 17
    if a == b then
      s = s + i
    end
  end
  return s
end
function M.concat()
  local mt = {
    __concat = function(a, b)
      return a.id .. "/" .. b.id
    end,
  }
  local a = setmetatable({ id = "path" }, mt)
  local s = 0
  for i = 1, 5000 do
    s = s + #(a .. { id = i })
  end
  return s
end
function M.tostring()
  local mt = {
    __tostring = function(t)
      return "@" .. t.id
    end,
  }
  local t = setmetatable({}, mt)
  local s = 0
  for i = 1, 5000 do
    t.id = i
    s = s + #tostring(t)
  end
  return s
end
function M.polymorphic_methods()
  local list = {}
  for k = 1, 20 do
    local factor = k
    list[k] = {
      step = function(self, x)
        return x * factor + self.offset
      end,
      offset = k * 2,
    }
  end
  local s = 0
  for i = 1, 20000 do
    s = s + list[i % 20 + 1]:step(i)
  end
  return s
end
function M.replace_method()
  local a = {
    f = function(x)
      return x + 1
    end,
  }
  local f = function(x)
    return x - 1
  end
  local s = 0
  for i = 1, 30000 do
    if i % 300 == 0 then
      a.f, f = f, a.f
    end
    s = s + a.f(i)
  end
  return s
end
function M.metatable_swap()
  local a, b = { __index = { x = 7 } }, { __index = { x = 11 } }
  local p = setmetatable({}, a)
  local s = 0
  for i = 1, 30000 do
    if i % 111 == 0 then
      a, b = b, a
      setmetatable(p, a)
    end
    s = s + p.x
  end
  return s
end
return M
