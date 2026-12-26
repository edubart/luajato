-- train
local M = {}
local a = {}
for i = 1, 12000 do
  a[i] = i % 191
end
function M.ipairs()
  local s = 0
  for i, v in ipairs(a) do
    s = s + i * v
  end
  return s
end
function M.pairs()
  local s = 0
  for i, v in pairs(a) do
    s = s + i * v
  end
  return s
end
function M.next()
  local k, v
  local s = 0
  repeat
    k, v = next(a, k)
    if k then
      s = s + k * v
    end
  until not k
  return s
end
function M.stateless()
  local function iter(t, i)
    if i > 1 then
      return i - 1, t[i - 1]
    end
  end
  local s = 0
  for i, v in iter, a, #a + 1 do
    s = s + i * v
  end
  return s
end
function M.stateful()
  local i = 0
  local function iter()
    i = i + 1
    if i <= #a then
      return i, a[i]
    end
  end
  local s = 0
  for j, v in iter do
    s = s + j * v
  end
  return s
end
function M.sparse_filter()
  local function next_odd(t, i)
    repeat
      i = i + 1
    until i > #t or t[i] % 2 == 1
    if t[i] then
      return i, t[i]
    end
  end
  local s = 0
  for i, v in next_odd, a, 0 do
    s = s + i * v
  end
  return s
end
function M.zip()
  local function iter(t, i)
    if i < #t then
      return i + 1, t[i + 1], t[#t - i]
    end
  end
  local s = 0
  for i, v, w in iter, a, 0 do
    s = s + i * v * w
  end
  return s
end
function M.chunked()
  local i = 0
  local function group()
    if i == #a then
      return
    end
    i = i + 4
    return a[i - 3], a[i - 2], a[i - 1], a[i]
  end
  local s = 0
  for w, x, y, z in group do
    s = s + w * x - y * z
  end
  return s
end
return M
