-- A case that exits early, even with status 0, never reaches this marker.
local write = io.write
assert(loadfile("worker.lua"))(...)
write("checked\n")
