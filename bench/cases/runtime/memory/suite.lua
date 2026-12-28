-- train
local M = {}
local function tree(d)
  if d == 0 then
    return { value = 1 }
  end
  return { tree(d - 1), tree(d - 1) }
end
local function count(t)
  return t.value or count(t[1]) + count(t[2])
end
function M.boehm()
  local long = tree(9)
  local s = 0
  for i = 1, 8 do
    local temp = tree(8)
    s = s + count(temp)
  end
  return s + count(long)
end
function M.pruning()
  local root = tree(9)
  local s = 0
  for i = 1, 300 do
    local t = root
    for j = 1, 5 do
      t = t[1 + (i * j) % 2]
    end
    t[1] = tree(i % 4)
    if i % 30 == 0 then
      s = s + count(root)
    end
  end
  return s
end
function M.old_to_young()
  local root = {}
  for i = 1, 1000 do
    root[i] = {}
  end
  collectgarbage("collect")
  for j = 1, 10 do
    for i, t in ipairs(root) do
      t.child = { id = i * j }
    end
  end
  local s = 0
  for i, t in ipairs(root) do
    s = s + t.child.id
  end
  return s
end
function M.cycles()
  local function cycle(n)
    local head = { id = 0 }
    local p = head
    for i = 1, n do
      p.next = { id = i, prev = p }
      p = p.next
    end
    p.next = head
    return p
  end
  local s = 0
  for j = 1, 90 do
    s = s + cycle(j).prev.id
  end
  collectgarbage("collect")
  return s
end
function M.weak_keys()
  local w = setmetatable({}, { __mode = "k" })
  local live = {}
  for i = 1, 6000 do
    local k = {}
    w[k] = i
    if i % 3 == 0 then
      live[#live + 1] = k
    end
  end
  collectgarbage("collect")
  collectgarbage("collect")
  local s = 0
  for _, v in pairs(w) do
    s = s + v
  end
  assert(#live == 2000 and w[live[1]] == 3)
  return s
end
function M.weak_values()
  local w = setmetatable({}, { __mode = "v" })
  local live = {}
  for i = 1, 5000 do
    w[i] = { i }
    if i % 4 == 0 then
      live[i] = w[i]
    end
  end
  collectgarbage("collect")
  local s = 0
  for i, v in pairs(w) do
    s = s + v[1]
  end
  assert(w[4] == live[4])
  return s
end
function M.short_strings()
  local t = {}
  for i = 1, 7000 do
    local key = "slot" .. (i % 1500)
    t[key] = (t[key] or 0) + i
  end
  local s = 0
  for k, v in pairs(t) do
    s = s + #k * v
  end
  return s
end
function M.long_strings()
  local a = {}
  for i = 1, 4000 do
    a[i] = ("abcdef"):rep(18) .. i
  end
  local s = 0
  for i, str in ipairs(a) do
    s = s + str:byte(-1) * #str
  end
  return s
end
function M.pool()
  local free = {}
  local s = 0
  for j = 1, 50 do
    local active = {}
    for i = 1, 200 do
      local v = table.remove(free) or {}
      v.id = j * i
      active[i] = v
    end
    for i, v in ipairs(active) do
      s = s + v.id
      free[i] = v
    end
  end
  return s
end
return M
