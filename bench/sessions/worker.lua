-- Each process owns one evolving application. Record every response for
-- independent validation outside all four timed phases.
local name, seed, kind, windows, requests = ...
local state = assert(tonumber(seed))
local function rand(limit)
  state = state * 48271 % 2147483647
  return state % limit + 1
end
windows, requests = tonumber(windows), tonumber(requests)
local paths = {}
for _, area in ipairs({ "documents", "game", "serialization" }) do
  paths[#paths + 1] = "cases/libraries/" .. area .. "/_lib/?.lua"
end
package.path, package.cpath = table.concat(paths, ";"), ""
local generate, request, oracle = assert(dofile("sessions/scenarios.lua")[name])()
local phases, results, times = {}, {}, {}
-- Build even the unused surge and mixed data on the control arm. Keep them
-- live until validation, giving both arms the same starting fixture set.
for p = 1, 3 do
  local buf = {}
  for i = 1, windows * requests do
    buf[i] = generate(rand, p)
  end
  phases[p] = buf
end
for p = 1, 4 do
  results[p], times[p] = {}, {}
end
local plan = kind == "control" and { 1, 1, 1, 1 } or { 1, 2, 3, 1 }
collectgarbage("collect")
local clock = os.clock
for p = 1, 4 do
  local input, out, elapsed = phases[plan[p]], results[p], times[p]
  for w = 1, windows do
    local start = clock()
    for i = (w - 1) * requests + 1, w * requests do
      out[i] = request(input[i])
    end
    elapsed[w] = clock() - start
  end
end
for p = 1, 4 do
  local sum = 0
  for i, q in ipairs(phases[plan[p]]) do
    local got = results[p][i]
    assert(got == oracle(q), ("response mismatch %s phase %d request %d"):format(name, p, i))
    for j = 1, #got do
      sum = (sum * 131 + got:byte(j)) % 2147483647
    end
    sum = (sum * 131 + 257) % 2147483647
  end
  local vals = {}
  for w = 1, windows do
    local t = math.floor(times[p][w] * 1e6 + 0.5)
    assert(t > 0, "window below timer resolution")
    vals[w] = t
  end
  io.write(table.concat(vals, ","), "\t", ("%.0f"):format(sum), "\n")
end
