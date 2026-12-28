-- Rebuild both derived tables without the counter VM, the workloads or a JIT.
local input = assert(arg[1], "expected COUNTS AUDIT COVERAGE")
assert(arg[2] and arg[3] and #arg == 3 and input ~= arg[2] and input ~= arg[3] and arg[2] ~= arg[3])
local dir = (arg[0]:match("^(.*)/") or ".") .. "/"
local audit <close> = assert(io.open(arg[2], "w"))
local cov <close> = assert(io.open(arg[3], "w"))
dofile(dir .. "summarize.lua")(dir, input, audit, cov)
