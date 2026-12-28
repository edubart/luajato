-- train
local M = {}
local dk = require("dkjson")
local json = require("json")

-- Encode a stream into a reusable buffer, then check the complete payload
-- against a second library with different parsing and type handling.
function M.dkjson_event_export()
  local state = { buffer = { "[" }, bufferlen = 1, keyorder = { "id", "kind", "value" } }
  for i = 1, 150 do
    if i > 1 then
      state.bufferlen = state.bufferlen + 1
      state.buffer[state.bufferlen] = ","
    end
    assert(dk.encode({ id = i, kind = "change", value = i % 9 == 0 }, state))
  end
  state.buffer[state.bufferlen + 1] = "]"
  local blob = table.concat(state.buffer)
  local rows = json.decode(blob)
  assert(#rows == 150)
  for i, row in ipairs(rows) do
    assert(row.kind == "change" and row.id == i and row.value == (i % 9 == 0))
  end
  return #blob
end

-- A patch document distinguishes null, absent, empty list and empty object.
function M.dkjson_merge_patch()
  local raw = "[" .. ('{"obsolete":null,"attrs":{},"tags":[],"active":false},'):rep(120) .. "{}]"
  local patch = dk.decode(raw, 1, dk.null)
  local function merge(target, changes)
    for k, v in pairs(changes) do
      if v == dk.null then
        target[k] = nil
      else
        target[k] = v
      end
    end
    return target
  end
  local rows = {}
  for i, p in ipairs(patch) do
    rows[i] = merge({ obsolete = true, id = i }, p)
  end
  local result = dk.encode(rows)
  local _, arrays = result:gsub('"tags":%[%]', "")
  local _, objects = result:gsub('"attrs":{}', "")
  assert(arrays == 120 and objects == 120 and rows[121].obsolete)
  for i = 1, 120 do
    assert(rows[i].obsolete == nil and rows[i].active == false)
  end
  return #result
end

function M.dkjson_exception_recovery()
  local rows, issues = {}, 0
  for i = 1, 160 do
    local row = { id = i }
    if i % 4 == 0 then
      row.parent = row
    end
    rows[i] = row
  end
  local text = dk.encode(rows, {
    exception = function(reason, value)
      assert(reason == "reference cycle")
      issues = issues + 1
      return dk.quotestring("link-" .. value.id)
    end,
  })
  local doc = json.decode(text)
  assert(#doc == 160 and issues == 40)
  local total = 0
  for i, r in ipairs(doc) do
    assert(r.id == i and r.parent == (i % 4 == 0 and "link-" .. i or nil))
    total = total + r.id
  end
  return total
end

function M.inspect_truncate()
  local graph = {}
  for i = 1, 100 do
    graph[i] = { label = "preview", index = i, body = ("word "):rep(i) }
  end
  local out = require("inspect")(graph, {
    process = function(value, path)
      if path[#path] == "body" then
        return "<" .. #value .. " bytes>"
      end
      return value
    end,
  })
  local _, found = out:gsub(" bytes>", "")
  assert(not out:find("word", 1, true) and found == 100 and out:find("<500 bytes>", 1, true))
  return #out
end

function M.serpent_workspace()
  local serpent = require("serpent")
  local t = {}
  for i = 1, 100 do
    t[i] = { line = i, name = "file" .. i, cache = { words = i * 19 } }
  end
  local blob = serpent.dump(t, { sortkeys = true, keyignore = { cache = true } })
  local ok, copy = serpent.load(blob)
  assert(ok and #copy == 100 and not blob:find("cache", 1, true))
  for i, r in ipairs(copy) do
    assert(r.cache == nil and r.line == i and r.name == "file" .. i)
  end
  return #blob
end
return M
