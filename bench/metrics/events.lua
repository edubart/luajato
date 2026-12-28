-- perf stat -x ';' --no-big-num, userspace events only.
local E = {
  names = {
    "cycles",
    "instructions",
    "cache-references",
    "cache-misses",
    "branch-misses",
  },
}
E.columns =
  "case\tengine\tround\tcpu\tcalls\tcpu_us\tpeak_kib\tcycles\tinstructions\tcache_refs\tcache_misses\tbranch_misses\trunning_pct\tpmu"
E.spec = table.concat(E.names, ":u,") .. ":u"
local allowed = {}
for _, name in ipairs(E.names) do
  allowed[name] = true
end
function E.parse(s)
  local pmu, counts, minimum = nil, {}, 100
  for line in s:gmatch("[^\n]+") do
    local v, event, ns, pct = line:match("^([^;]*);[^;]*;([^;]+);([^;]*);([^;]*);")
    if event then
      local unit, key = event:match("^([%w_]+)/([%w%-]+)/u$")
      if not unit then
        unit, key = "cpu", event:match("^([%w%-]+):u$")
      end
      assert(allowed[key], "unknown perf event " .. event)
      -- Hybrid CPUs emit an extra <not counted> line for the inactive PMU.
      if v ~= "<not counted>" and v ~= "<not supported>" then
        local n = math.tointeger(v)
        local ratio = tonumber(pct)
        assert(
          n and n >= 0 and ratio and ratio >= 0 and ratio <= 100 and tonumber(ns),
          "malformed counter"
        )
        assert((not pmu or pmu == unit) and counts[key] == nil, "mixed PMUs or repeated counter")
        if tonumber(ns) > 0 and ratio > 0 then
          pmu = unit
          counts[key] = n
          minimum = math.min(minimum, ratio)
        end
      end
    else
      assert(line:match("^#") or line:match("^%s*$"), "unexpected perf output " .. line)
    end
  end
  local values = {}
  local available = 0
  for i, key in ipairs(E.names) do
    values[i] = counts[key] or "-"
    if counts[key] then
      available = available + 1
    end
  end
  values[#values + 1] = pmu and ("%.2f"):format(minimum) or "-"
  values[#values + 1] = pmu or "-"
  return table.concat(values, "\t"), available, pmu
end
return E
