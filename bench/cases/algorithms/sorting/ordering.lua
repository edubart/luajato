-- train
-- profiles: bubble insertion selection merge heap counting radix builtin three_way quickselect median_of_medians
local M = {}
local function original(n)
  local a = {}
  for i = 1, n do
    a[i] = (i * 7919 + i * i) % 2047 + 1
  end
  return a
end

-- Change input order without changing the multiset or the reference answer.
-- Generate permutations outside the clock. Each call gets a fresh copy.
local fixture
local function data(n)
  if not fixture then
    return original(n)
  end
  local a = {}
  for i = 1, n do
    a[i] = fixture[i]
  end
  return a
end
local sizes = {
  bubble = 350,
  insertion = 600,
  selection = 500,
  merge = 2000,
  heap = 2500,
  counting = 8000,
  radix = 4000,
  builtin = 8000,
  three_way = 2500,
  quickselect = 5000,
  median_of_medians = 5000,
}
function M.configure(name, profile, seed)
  local n = assert(sizes[name])
  fixture = original(n)
  table.sort(fixture)
  local state = seed % 2147483646 + 1
  local function index(i)
    state = state * 48271 % 2147483647
    return state % i + 1
  end
  if profile == "reverse" then
    for i = 1, math.floor(n / 2) do
      fixture[i], fixture[n - i + 1] = fixture[n - i + 1], fixture[i]
    end
  elseif profile == "shuffle" then
    for i = n, 2, -1 do
      local j = index(i)
      fixture[i], fixture[j] = fixture[j], fixture[i]
    end
  elseif profile == "runs" then
    for _ = 1, math.ceil(n / 64) do
      local i, j = index(n), index(n)
      fixture[i], fixture[j] = fixture[j], fixture[i]
    end
  else
    assert(profile == "sorted")
  end
end
local function verify_sorted(a)
  local reference = original(#a)
  table.sort(reference)
  for i, v in ipairs(reference) do
    assert(a[i] == v, "wrong sorted element at " .. i)
  end
end
M.verify = {}
for k in pairs(sizes) do
  if k ~= "quickselect" and k ~= "median_of_medians" then
    M.verify[k] = verify_sorted
  end
end

local function sort(f, n)
  local a = data(n)
  f(a)
  local s = 0
  for i, x in ipairs(a) do
    assert(i == 1 or x >= a[i - 1])
    s = s + i * x
  end
  assert(#a == n)
  return s, a
end

function M.bubble()
  return sort(require("sorting.bubblesort"), 350)
end
function M.insertion()
  return sort(require("sorting.insertionsort"), 600)
end
function M.selection()
  return sort(require("sorting.selectionsort"), 500)
end
function M.merge()
  return sort(require("sorting.mergesort"), 2000)
end
function M.heap()
  return sort(require("sorting.heapsort"), 2500)
end
function M.counting()
  return sort(require("sorting.countingsort"), 8000)
end
function M.radix()
  return sort(require("sorting.radixsort")(32), 4000)
end
function M.builtin()
  return sort(table.sort, 8000)
end
local function midpoint(a, b)
  return math.floor((a + b) / 2)
end
function M.three_way()
  return sort(require("sorting.quicksort")(midpoint), 2500)
end

function M.stable()
  local a = {}
  for i = 1, 1500 do
    a[i] = { id = i, group = i % 19 }
  end
  require("sorting.stabilize")(table.sort)(a, function(x, y)
    return x.group < y.group
  end)
  local s = 0
  for i = 2, #a do
    local x, y = a[i - 1], a[i]
    assert(x.group < y.group or (x.group == y.group and x.id < y.id))
    s = s + i * y.id
  end
  return s
end

local function select_rank(f)
  local a = data(5000)
  local s = 0
  for _, rank in ipairs({ 25, 1250, 2500, 4990 }) do
    local i = f(a, rank)
    local x = a[i]
    for j = 1, i - 1 do
      assert(a[j] <= x)
    end
    for j = i + 1, #a do
      assert(a[j] >= x)
    end
    s = s * 2048 + x
  end
  return s
end
function M.quickselect()
  return select_rank(require("sorting.quickselect")(function()
    return midpoint
  end))
end
function M.median_of_medians()
  return select_rank(require("sorting.quickselect_median_of_medians"))
end
function M.binary_search()
  local f = require("searches.binary_search")
  local a, s = {}, 0
  for i = 1, 8192 do
    a[i] = 2 * i
  end
  for i = 1, 8000 do
    s = s + f(a, i * 773 % 16384) * i
  end
  return s
end
function M.linear_search()
  local f = require("searches.linear_search")
  local a, s = data(1000), 0
  for i = 1, 300 do
    s = s + (f(a, i * 17 % 2048) or 0)
  end
  return s
end
return M
