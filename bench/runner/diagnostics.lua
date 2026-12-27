-- Intrusive data collection runs in separate processes. The diagnostic build
-- emits compiler costs without the verbose region log from the release build.
local D = {}
D.header =
  "case\tcalls\tmaxrss_kib\tcandidates\tcompiled\trejected\tentries\tdeopts\tinlined\tinline_entries\trecompiles\tt2_bytes\tcommon_reason\tt1_pieces\tt1_bytes\tt1_ns\tt2_pieces\tt2_bytes_cost\tt2_ns"
function D.collect(execute, withCost)
  local ok, text = execute("trace")
  if not ok then
    return nil, text
  end
  local summary, peak, bytes, versions = {}, nil, 0, 0
  local reasons = {}
  local parsed = 0
  for line in text:gmatch("[^\n]+") do
    if line:match("^%[jit%] tier2: candidates") then
      summary = {
        line:match(
          "candidates (%d+), compiled (%d+), rejected (%d+); entries (%d+); deopts (%d+); inlined: compiled (%d+), entries (%d+)$"
        ),
      }
    elseif line:match("^%[jit%] tier2:") then
      local length, version = line:match("(%d+) bytes, %d+ inlined, version (%d+)")
      if length then
        parsed = parsed + 1
        bytes = bytes + tonumber(length)
        if tonumber(version) > 1 then
          versions = versions + 1
        end
      end
      local reason = line:match("as in tier 1: op %d+, line %-?%d+: (.+)")
        or line:match("reject .-%): (.+)")
      if reason then
        reason = reason:gsub("[^%w .:_%-]", "?")
        reasons[reason] = (reasons[reason] or 0) + 1
      end
    elseif line:match("^rss %d+$") then
      peak = line:match("%d+")
    else
      return nil, "unexpected diagnostic output: " .. line
    end
  end
  if #summary ~= 7 then
    return nil, "missing LuaJato tier 2 statistics"
  end
  if parsed ~= tonumber(summary[2]) then
    return nil, "tier 2 trace does not match compiler event count"
  end
  local common, n = "-", 0
  for k, v in pairs(reasons) do
    if v > n or v == n and k < common then
      common, n = k, v
    end
  end
  local cost = "-\t-\t-\t-\t-\t-"
  if withCost then
    local good, s = execute("cost")
    if
      not good
      or not s:match("^%[jit%] cost%-clock: process%-cpu\n%[jit%] cost: %d+ %d+ %d+ %d+ %d+ %d+\n$")
    then
      return nil, "expected a CPU-time -DLUAJ_STATS build, rebuild stats-extensive: " .. s:sub(-500)
    end
    cost = s:match("cost: (.-)\n"):gsub(" ", "\t")
  end
  return table.concat(
    { peak or "-", table.concat(summary, "\t"), versions, bytes, common, cost },
    "\t"
  )
end
return D
