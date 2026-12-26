-- train
local M = {}
local function ds(name)
  return require("data_structures." .. name).new()
end
local function stream(name)
  local d = ds(name)
  local s = 0
  for i = 1, 3000 do
    d:push(i * 43 % 5003)
    if i % 3 == 0 then
      s = s + i * d:pop()
    end
  end
  for i = 1, 2000 do
    s = s + i * d:pop()
  end
  assert(d:empty())
  return s
end
function M.linked_queue()
  return stream("linked_queue")
end
function M.linked_stack()
  return stream("linked_stack")
end
function M.array_stack()
  return stream("table_stack")
end
function M.priority_queue()
  return stream("heap")
end
function M.running_median()
  local d, s = ds("median_heap"), 0
  for i = 1, 3000 do
    d:push(i * 499 % 1999)
    s = s + d:top()
  end
  return s
end
local function deque(name)
  local q, s = require("data_structures." .. name).new({}), 0
  for i = 1, 4000 do
    if i % 2 == 0 then
      q:push_head(i)
    else
      q:push_tail(i)
    end
  end
  for i = 1, 4000 do
    s = s + i * (i % 3 == 0 and q:pop_head() or q:pop_tail())
  end
  return s
end
function M.deque()
  return deque("linked_deque")
end
function M.double_ended_array()
  return deque("table_list")
end
local function index(name)
  local t = ds("sorted_set." .. name)
  for i = 1, 1000 do
    t:insert(i * 131 % 1009)
  end
  for i = 1, 200 do
    t:remove(i * 131 % 1009)
  end
  local s = 0
  for k in t:range_ascending(100, 800) do
    s = s + k
  end
  for i = 1, 1000 do
    if t:has(i) then
      s = s + i * i
    end
  end
  return s
end
function M.btree()
  return index("btree")
end
function M.bst()
  return index("binary_search_tree")
end
function M.sorted_vector()
  return index("sorted_table")
end
function M.disjoint_set()
  local d = ds("union_find")
  for i = 1, 4096 do
    d:make_set(i)
  end
  for j = 0, 9 do
    local step = 2 ^ j
    for i = 1, 4096, step * 2 do
      d:union(i, i + step)
    end
  end
  local s = 0
  for i = 1, 4096 do
    s = s + d:find(i)
  end
  return s
end
function M.segment_tree()
  local a, s = {}, 0
  for i = 1, 2048 do
    a[i] = i
  end
  local t = require("data_structures.segment_tree").new(math.max, a)
  for i = 1, 1000 do
    t:update(i * 431 % 2048 + 1, i * 177 % 4096)
    s = s + t:aggregate(i, i + 499)
  end
  return s
end
function M.prefix_ranges()
  local t = require("data_structures.prefix_aggregate_list").new(function(a, b)
    return a + b
  end, function(a, b)
    return a - b
  end, { 1 })
  for i = 2, 8000 do
    t:append(i % 97)
  end
  local s = 0
  for i = 1, 6000 do
    s = s + t:aggregate(i, i + i % 1999)
  end
  return s
end
return M
