-- Hyperfine 2 JSON uses seconds, bytes and counts. The process includes
-- loading, warmup and verification, so never call these loop-only counters.
local json = dofile("cases/libraries/serialization/_lib/dkjson.lua")
local H = {}
local events = dofile("metrics/events.lua")
function H.parse(text)
  local t, pos = json.decode(text)
  assert(
    t and text:sub(pos):match("^%s*$") and t.schema_version == 2 and #t.results == 1,
    "expected one Hyperfine 2 result"
  )
  local measurements = t.results[1].measurements
  local s = measurements[1]
  assert(#measurements == 1 and s.exit_code == 0, "invalid Hyperfine sample")
  local function read(k, unit)
    local v = s[k]
    if not v then
      return
    end
    assert(
      v.unit == unit and type(v.value) == "number" and v.value >= 0 and v.value < math.huge,
      "invalid Hyperfine metric " .. k
    )
    return v.value
  end
  local us = math.floor(assert(read("time_cpu", "second")) * 1e6 + 0.5)
  local peak = math.ceil(assert(read("memory_peak_resident", "byte")) / 1024)
  assert(us > 0 and peak > 0, "missing process CPU time or RSS")
  local values = {}
  local available = 0
  for i, event in ipairs(events.names) do
    local k = event == "cycles" and "cpu_cycles" or event:gsub("-", "_")
    local v = read(k)
    if v then
      assert(math.tointeger(v), "noninteger hardware event")
      values[i] = math.tointeger(v)
      available = available + 1
    else
      values[i] = "-"
    end
  end
  -- Some hybrid hosts return zero for every event on one class of CPU.
  -- A successful Lua process necessarily executed instructions and cycles.
  if values[1] == 0 or values[2] == 0 or (values[1] == "-" and values[2] == "-") then
    for i = 1, #events.names do
      values[i] = "-"
    end
    available = 0
  end
  values[#values + 1] = "-"
  values[#values + 1] = available > 0 and "hyperfine" or "-"
  values[#values + 1] = us
  values[#values + 1] = peak
  return table.concat(values, "\t"), available
end
return H
