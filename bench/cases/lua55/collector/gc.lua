-- evaluation 55
local M = {}
local function churn(mode)
  collectgarbage(mode)
  local buffer = {}
  local s = 0
  for i = 1, 15000 do
    local k = i % 256 + 1
    local old = buffer[k]
    if old then
      s = s + old.id
    end
    buffer[k] = { id = i, values = { i, -i, i % 91 } }
  end
  return s + buffer[1].id
end
function M.incremental()
  return churn("incremental")
end
function M.generational()
  return churn("generational")
end
function M.ephemerons()
  local cache = setmetatable({}, { __mode = "k" })
  local root = {}
  local function fill()
    for i = 1, 4000 do
      local k = { i }
      cache[k] = { key = k, value = i }
      if i % 10 == 0 then
        root[#root + 1] = k
      end
    end
  end
  fill()
  collectgarbage("collect")
  collectgarbage("collect")
  local s = 0
  for k, v in pairs(cache) do
    assert(k == v.key)
    s = s + v.value
  end
  assert(cache[root[1]].value == 10)
  return s
end
function M.finalizer_resurrection()
  local live = {}
  local mt = {
    __gc = function(o)
      live[o.i] = o
    end,
  }
  local function allocate()
    for i = 1, 900 do
      setmetatable({ i = i }, mt)
    end
  end
  allocate()
  collectgarbage("collect")
  collectgarbage("collect")
  local s = 0
  for i = 1, 900 do
    s = s + live[i].i
  end
  return s
end
return M
