-- Drive the unmodified correctness path. Instrument only run() on the
-- second invocation, which check mode already marks for deeper validation.
local id, file, name, kind, size = ...
local expected = assert(dofile("expected.lua")[id])
local worker <close> = assert(io.open("worker.lua"))
local source, n = worker:read("a"):gsub(
  "local result, payload = run%(%)",
  [[local result, payload
    if deep then
      result, payload = bench_capture(run)
    else
      result, payload = run()
    end]]
)
assert(n == 1, "worker invocation changed")
local capture = assert(bench_capture)
local write = io.write
bench_capture, bench_names = nil, nil
-- Make the local counter available only to the prepared worker.
local loadWorker = assert(
  load("local bench_capture = ...; return function(...)\n" .. source .. "\nend", "@worker.lua")
)
loadWorker(capture)(file, name, kind, size, "check", 0, expected, 2)
write("\nchecked\n")
