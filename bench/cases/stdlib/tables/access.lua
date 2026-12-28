-- train
local M = {}
local values, keys = {}, {}
for i = 1, 4096 do
  values[i] = i % 89
  keys[i] = "key_" .. i
end
function M.dense_read()
  local s = 0
  for j = 1, 10 do
    for i = 1, #values do
      s = s + values[i] * i
    end
  end
  return s
end
function M.strided()
  local s = 0
  for i = 1, 50000 do
    s = s + values[i * 1877 % 4096 + 1]
  end
  return s
end
function M.sparse_numbers()
  local t = {}
  for i = 1, 5000 do
    t[i * 99991] = i
  end
  local s = 0
  for i = 1, 7500 do
    s = s + (t[i * 99991] or 3)
  end
  return s
end
function M.fractional()
  local t = {}
  for i = 1, 5000 do
    t[i + 0.25] = i
  end
  local s = 0
  for i = 1, 5000 do
    s = s + t[i + 0.25]
  end
  return s
end
function M.identity()
  local t, k = {}, {}
  for i = 1, 5000 do
    k[i] = { id = i }
    t[k[i]] = i
  end
  local s = 0
  for _, obj in ipairs(k) do
    s = s + t[obj]
  end
  return s
end
function M.functions_as_keys()
  local handlers = {}
  for i = 1, 1500 do
    handlers[function(x)
      return i * x
    end] = i
  end
  local s = 0
  for fn, v in pairs(handlers) do
    s = s + fn(v)
  end
  return s
end
function M.string_hits()
  local t, s = {}, 0
  for i, k in ipairs(keys) do
    t[k] = values[i]
  end
  for j = 1, 10 do
    for i, k in ipairs(keys) do
      s = s + t[k] * i
    end
  end
  return s
end
function M.negative_cache()
  local t, s = {}, 0
  for i = 1, 4096, 9 do
    t[keys[i]] = i
  end
  for j = 1, 8 do
    for i, k in ipairs(keys) do
      s = s + (t[k] or i % 17)
    end
  end
  return s
end
function M.delete_reinsert()
  local t, s = {}, 0
  for i = 1, 4096 do
    t[keys[i]] = i
  end
  for i = 1, 4096 do
    local k = keys[i]
    s = s + t[k]
    t[k] = nil
    t[i] = s
  end
  return t[4000] + s
end
function M.raw_ops()
  local t = setmetatable({}, { __index = error, __newindex = error })
  local n = 0
  for i = 1, 12000 do
    rawset(t, i, i % 29)
    n = n + rawget(t, i)
  end
  return n
end
function M.front_queue()
  local q, s = {}, 0
  for i = 1, 1600 do
    table.insert(q, i)
    if i > 200 then
      s = s + table.remove(q, 1)
    end
  end
  return s + #q
end
function M.middle_splice()
  local t = {}
  for i = 1, 800 do
    table.insert(t, math.floor(i / 2) + 1, i)
  end
  local s = 0
  for i = 1, 500 do
    s = s + i * table.remove(t, 80)
  end
  return s
end
function M.index_zero()
  local t = { [0] = 0 }
  for i = 1, 16000 do
    t[i] = t[i - 1] + i
  end
  return t[#t]
end
function M.mixed_constructor()
  local a = {}
  for i = 1, 4000 do
    a[i] = { i, 2 * i, 3 * i, x = i, y = -i, tag = "p" }
  end
  local s = 0
  for i, v in ipairs(a) do
    s = s + v[3] + v.x * i
  end
  return s
end
function M.reverse_fill()
  local t = {}
  for i = 16000, 1, -1 do
    t[i] = i * 3
  end
  assert(#t == 16000)
  local s = 0
  for _, v in ipairs(t) do
    s = s + v
  end
  return s
end
function M.matrix_transpose()
  local a, b = {}, {}
  for i = 1, 128 do
    a[i] = {}
    b[i] = {}
    for j = 1, 128 do
      a[i][j] = i * 5 + j
    end
  end
  for i = 1, 128 do
    for j = 1, 128 do
      b[j][i] = a[i][j]
    end
  end
  local s = 0
  for i = 1, 128 do
    s = s + b[i][17]
  end
  return s
end
return M
