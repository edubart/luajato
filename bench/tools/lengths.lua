-- Whole processes of two builds, from start to exit (lengths.sh).
--   lengths.lua plan OUT JOBS A B LENGTHS IDS-FILE   writes OUT/plan.tsv and OUT/jobs.1 to JOBS
--   lengths.lua plan OUT JOBS A B heavy              the same for the programs of heavy/
--   lengths.lua sum OUT JOBS LIMIT                   reads OUT/times.1 to JOBS
local mode, out, jobs = arg[1], arg[2], tonumber(arg[3])

if mode == "plan" then
  local a, b, lengths, ids = table.unpack(arg, 4)
  local plan <close> = assert(io.open(out .. "/plan.tsv", "w"))
  local files, count = {}, {}
  for i = 1, jobs do
    files[i], count[i] = assert(io.open(out .. "/jobs." .. i, "w")), 0
  end
  local turn = 0
  local function add(id, length, ...) -- both builds, one after the other on the same core
    local f = turn % jobs + 1
    for _, build in ipairs({ a, b }) do
      files[f]:write(select("#", ...) + 1, "\0", build, "\0", table.concat({ ... }, "\0"), "\0")
    end
    plan:write(f, "\t", count[f] + 1, "\t", id, "\t", length, "\n")
    count[f] = count[f] + 2
  end
  if lengths == "heavy" then
    for path in assert(io.popen("ls heavy/*.lua")):lines() do
      add(path:match("([%w_]+)%.lua"), "heavy", path)
      turn = turn + 1
    end
  else
    local wanted, expected = {}, dofile("expected.lua")
    for id in io.lines(ids) do
      wanted[id] = true
    end
    local function quote(s)
      return "'" .. s:gsub("'", "'\\''") .. "'"
    end
    for _, c in ipairs(dofile("catalog.lua")) do
      if wanted[c.id] then
        local words = { "worker.lua", c.file, c.name, c.kind, c.size }
        local function with(...)
          return table.unpack(table.move({ ... }, 1, select("#", ...), 6, { table.unpack(words) }))
        end
        -- a length is as many calls as take stock Lua so long; 0 is one call
        local cmd = { quote(arg[-1]) }
        for _, w in ipairs({ with("time", "2", expected[c.id], "0", "1", "0") }) do
          cmd[#cmd + 1] = quote(w)
        end
        local p <close> = assert(io.popen(table.concat(cmd, " ")))
        local n, us = p:read("a"):match("^%d+ %d+ (%d+) (%d+)")
        assert(n, "stock Lua fails in " .. c.id)
        for ms in lengths:gmatch("%d+") do
          local calls = math.max(1, math.floor(ms * 1000 * n / us + 0.5))
          if ms == "0" or math.abs(calls * us / n / (ms * 1000) - 1) < 1 / 3 then
            add(c.id, ms, with("check", "0", expected[c.id], tostring(calls)))
          end
        end
        turn = turn + 1
      end
    end
  end
  for _, f in ipairs(files) do
    assert(f:close())
  end
  return
end

local limit, times = tonumber(arg[4]), {}
for i = 1, jobs do
  times[i] = {}
  for l in io.lines(out .. "/times." .. i) do
    local job, us, status = l:match("^(%d+)\t(%S+)\t(%d+)$")
    job = tonumber(job)
    times[i][job] = times[i][job] or {}
    table.insert(times[i][job], status == "0" and tonumber(us) or false)
  end
end
local function time(t, id) -- mean of the fastest third: what disturbs a run makes it slower
  for _, x in ipairs(t) do
    assert(x, "wrong answer or crash in " .. id)
  end
  table.sort(t)
  local n, s = (#t + 1) // 3, 0
  n = math.max(n, 1)
  for i = 1, n do
    s = s + t[i]
  end
  return s / n
end
local order, groups = {}, {}
local tsv <close> = assert(io.open(out .. "/lengths.tsv", "w"))
tsv:write("case\tms\tA_us\tB_us\n")
for l in io.lines(out .. "/plan.tsv") do
  local f, j, id, length = l:match("^(%d+)\t(%d+)\t(%S+)\t(%S+)$")
  local t = times[tonumber(f)]
  local a, b = time(t[tonumber(j)], id), time(t[j + 1], id)
  tsv:write(("%s\t%s\t%.0f\t%.0f\n"):format(id, length, a, b))
  if not groups[length] then
    groups[length] = {}
    order[#order + 1] = length
  end
  table.insert(groups[length], { id = id, a = a, b = b, ratio = a / b })
end
print("ms\tcases\tA/B\tof sums\tB 5% faster\tslower")
for _, length in ipairs(order) do
  local g, logs, a, b, up, down = groups[length], 0, 0, 0, 0, 0
  for _, c in ipairs(g) do
    logs, a, b = logs + math.log(c.ratio), a + c.a, b + c.b
    up, down = up + (c.ratio > 1.05 and 1 or 0), down + (c.ratio < 1 / 1.05 and 1 or 0)
  end
  print(("%s\t%d\t%.3f\t%.3f\t%d\t%d"):format(length, #g, math.exp(logs / #g), a / b, up, down))
end
for _, length in ipairs(order) do
  local g = groups[length]
  table.sort(g, function(x, y)
    return x.ratio < y.ratio
  end)
  for i = 1, math.min(limit, #g) do
    print(("%s\t%.3f\t%s\t%.1f to %.1f ms"):format(length, g[i].ratio, g[i].id, g[i].a / 1e3, g[i].b / 1e3))
  end
end
