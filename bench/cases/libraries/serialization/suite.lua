-- train
local M = {}
local records = {}
for i = 1, 250 do
  records[i] =
    { id = i, active = i % 5 == 0, name = "p" .. i .. ' "test"\n', scores = { i % 13, i % 17 } }
end
local json = require("json")
local dk = require("dkjson")
local doc = json.encode(records)
local function verify(t)
  local s = 0
  assert(#t == #records)
  for i, r in ipairs(t) do
    assert(r.id == i and r.name == records[i].name and r.active == records[i].active)
    assert(#r.scores == 2 and r.scores[1] == i % 13 and r.scores[2] == i % 17)
    s = s + i * r.scores[1] + r.scores[2]
  end
  return s
end
function M.rxi_decode()
  return verify(json.decode(doc))
end
function M.dkjson_decode()
  return verify(dk.decode(doc))
end
local function encoded(s)
  local _, names = s:gsub('"name"', "")
  assert(names == #records)
  return #s, s
end
M.verify = {
  dkjson_encode = function(s)
    verify(json.decode(s))
  end,
  rxi_encode = function(s)
    verify(dk.decode(s))
  end,
  dkjson_pretty = function(s)
    verify(json.decode(s))
  end,
}
function M.dkjson_encode()
  return encoded(dk.encode(records))
end
function M.rxi_encode()
  return encoded(json.encode(records))
end
function M.dkjson_utf16()
  local t = dk.decode("[" .. ('"a\\u00fc\\ud83d\\ude00",'):rep(500) .. "null]", 1, dk.null)
  assert(t[501] == dk.null)
  return t[400] .. #t
end
function M.dkjson_stream()
  local s = (' [1,2,3,"item"] '):rep(400)
  local pos, total = 1, 0
  for i = 1, 400 do
    local t, nextpos = dk.decode(s, pos)
    total = total + nextpos + t[2]
    pos = nextpos
  end
  return total
end
function M.rxi_bad_documents()
  local n = 0
  for i = 1, 80 do
    local ok = pcall(json.decode, ("[1,2,3,"):rep(i) .. "}")
    if not ok then
      n = n + 1
    end
  end
  assert(n == 80)
  return n
end
function M.serpent_graph()
  local ser = require("serpent")
  local t = {}
  for i = 1, 150 do
    t[i] = { id = i, parent = t[i - 1], root = t }
  end
  local s = ser.dump(t, { sortkeys = true })
  local ok, u = ser.load(s)
  assert(ok and u[148].parent == u[147] and u[10].root == u)
  return #s
end
function M.serpent_line()
  local line = require("serpent").line(records, { sortkeys = true, comment = false })
  assert(line:match("scores"))
  return #line
end
function M.inspect_tree()
  local s = require("inspect")(records)
  assert(s:find("scores"))
  return #s
end
function M.inspect_cycles()
  local t = {}
  for i = 1, 300 do
    t[i] = { self = t, key = i }
  end
  local s = require("inspect")(t, { depth = 4 })
  local _, n = s:gsub("<table 1>", "")
  assert(n >= 300)
  return #s
end
function M.dkjson_pretty()
  local s = dk.encode(records, { indent = true, keyorder = { "id", "active", "name", "scores" } })
  assert(s:find('"id":1') and s:find("\n"))
  return #s, s
end

function M.dkjson_rejections()
  local s = 0
  for i = 1, 80 do
    local obj, pos, err = dk.decode(('[{"a":1},'):rep(i) .. "!")
    assert(not obj and err)
    s = s + pos
  end
  return s
end

function M.dkjson_custom_types()
  local mt = {
    __tojson = function(self)
      return dk.quotestring(self.currency .. ":" .. self.cents)
    end,
  }
  local cart = {}
  for i = 1, 300 do
    cart[i] = setmetatable({ currency = "USD", cents = 99 * i }, mt)
  end
  local decoded = dk.decode(dk.encode(cart))
  for i, v in ipairs(decoded) do
    assert(v == "USD:" .. (99 * i))
  end
  return #decoded
end
return M
