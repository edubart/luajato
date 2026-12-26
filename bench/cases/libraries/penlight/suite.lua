-- train
local M = {}
local List = require("pl.List")
local tx = require("pl.tablex")
local data = List.range(1, 3000)
function M.list_pipeline()
  return data
    :map(function(x)
      return x * 3
    end)
    :filter(function(x)
      return x % 5 == 1
    end)
    :reduce(function(a, b)
      return a + b
    end)
end
function M.slice_assign()
  local t = data:clone()
  for i = 1, 120 do
    t:slice_assign(i, i + 19, t:slice(i + 10, i + 29):reverse())
  end
  return t[100] + t[140]
end
function M.set_math()
  local Set = require("pl.Set")
  local a, b = Set(data), Set(List.range(1501, 5000))
  local s = 0
  for i in pairs(a * b) do
    s = s + i
  end
  return s
end
function M.ordered_map()
  local d = require("pl.OrderedMap")()
  for i = 1, 1200 do
    d["k" .. i] = i
  end
  local s = 0
  for k, v in d:iter() do
    s = s + #k * v
  end
  return s
end
function M.deepcopy()
  local a = {}
  for i = 1, 800 do
    a[i] = { parent = a, x = i, y = -i }
  end
  local b = tx.deepcopy(a)
  assert(b[10].parent == b and b[10] ~= a[10])
  return b[500].y + #b
end
function M.deepcompare()
  local a, b = {}, {}
  for i = 1, 1500 do
    a[i] = { x = i, y = -i }
    b[i] = { x = i, y = -i }
  end
  assert(tx.deepcompare(a, b))
  b[1000].y = 0
  assert(not tx.deepcompare(a, b))
  return #a
end
function M.table_count()
  local t = tx.count_map(tx.map(function(i)
    return i % 53
  end, data))
  return t[2] * 1000 + t[50]
end
function M.stringx()
  local sx = require("pl.stringx")
  local s = 0
  for i = 1, 500 do
    local cols = sx.split(sx.strip("   item," .. i .. ",12,active   "), ",")
    s = s + tonumber(cols[2])
  end
  return s
end
function M.lua_lexer()
  local lex = require("pl.lexer")
  local code = ("local x = f(10, 'hi') -- note\nif x then x = x + 1 end\n"):rep(120)
  local n = 0
  for kind, v in lex.lua(code) do
    n = n + #kind + #tostring(v)
  end
  return n
end
function M.pretty_print()
  local t = {}
  for i = 1, 300 do
    t[i] = { name = "p" .. i, x = i * 3 }
  end
  return #require("pl.pretty").write(t)
end
function M.comprehension()
  local f = require("pl.comprehension").new()("x*x for x if x%2==1")
  local a = f(data)
  return #a + a[1500], a
end
M.verify = {
  comprehension = function(a)
    assert(#a == 1500)
    for i, x in ipairs(a) do
      assert(x == (2 * i - 1) ^ 2)
    end
  end,
}
return M
