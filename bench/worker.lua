-- Lua 5.1 syntax for the child process. The driver runs on Lua 5.5.
local path, name, kind, size, mode, target, expected = ...
local clock, write = os.clock, io.write
local repetitions, batches, calls, profile, seed, replay = select(8, ...)
local verify
local function prepare()
  local area = path:match("^(.+)/")
  package.path = area .. "/_lib/?.lua;cases/algorithms/_lib/src/?.lua"
  package.cpath = ""
  if kind == "awfy" then
    local test = dofile(path)
    return function()
      assert(test:inner_benchmark_loop(tonumber(size)), name)
      return "verified"
    end
  elseif kind == "sunspider" then
    local run = dofile(path)
    return function()
      run() -- Each port asserts the published answer.
      return "verified"
    end
  elseif kind == "" then
    local module = dofile(path)
    if profile and profile ~= "fixed" then
      assert(module.configure, "input profiles require a configurable case")(
        name,
        profile,
        tonumber(seed)
      )
    end
    verify = module.verify and module.verify[name]
    return assert(module[name], name)
  end
  local program = assert(loadfile(path))
  arg = { size }
  local out
  io.write = function(...)
    for i = 1, select("#", ...) do
      out[#out + 1] = tostring(select(i, ...))
    end
  end
  print = function(...)
    for i = 1, select("#", ...) do
      if i > 1 then
        out[#out + 1] = "\t"
      end
      out[#out + 1] = tostring(select(i, ...))
    end
    out[#out + 1] = "\n"
  end
  return function()
    out = {}
    program()
    if kind == "loop" then
      -- Old loops concatenate numbers with VM-specific tostring precision.
      local s = table.concat(out):gsub("(%-?%d+)%.0(%s)", "%1%2")
      if name == "twolevel" then
        return ("%.12g"):format(tonumber(s))
      end
      return s
    end
    return table.concat(out)
  end
end
local run = prepare()
local function checked(deep)
  local result, payload = run()
  assert(type(result) == "number" or type(result) == "string", "missing scalar result")
  local s = tostring(result)
  assert(#s > 0 and not s:find("%z"), "empty or binary result")
  if mode ~= "probe" and expected and s ~= expected then
    error(("expected %q, got %q"):format(expected, s))
  end
  if deep and verify then
    verify(payload)
  end
  return s
end
local start = clock()
local first = checked()
local cold = clock() - start
if mode == "probe" then
  write(first)
elseif mode == "check" or mode == "train" then
  for i = 2, tonumber(repetitions) or 2 do
    checked(mode == "check" and i == tonumber(repetitions))
  end
elseif mode == "time" or mode == "diagnose" then
  -- With --calls all engines use the exact same call boundaries, without calibration.
  -- Diagnostic replays follow the same schedule as round one without logging in timed processes.
  local n = tonumber(calls) or 0
  local warmup, duration = 0, 0
  local function batch()
    local t = clock()
    for _ = 1, n do
      checked()
    end
    return clock() - t
  end
  target = tonumber(target) / 1000
  if replay then
    local count = 1
    while warmup < tonumber(replay) do
      local saved = n
      n = count
      batch()
      warmup = warmup + count
      count = count * 2
      n = saved
    end
    assert(warmup == tonumber(replay))
  elseif n == 0 then
    n = 1
    repeat
      duration = batch()
      warmup = warmup + n
      if duration < target / 2 then
        n = 2 * n
      end
    until duration >= target / 2
    n = math.max(1, math.ceil(target * n / duration))
  end
  local times = {}
  for i = 1, tonumber(batches) do
    local elapsed = batch()
    assert(elapsed > 0 or mode == "diagnose", "below timer resolution, increase --calls")
    times[i] = ("%.0f"):format(elapsed * 1e6)
  end
  -- Validate a complete payload after timing, in the same hot process.
  if mode == "time" and verify then
    checked(true)
  end
  if mode == "time" then
    write(("%.0f %d %d %s\n"):format(cold * 1e6, warmup, n, table.concat(times, ",")))
  end
else
  error("unknown worker mode")
end
