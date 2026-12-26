local dir = ...
local c = assert(io.open(dir .. "/ctl", "w"))
local a = assert(io.open(dir .. "/ack", "r"))
local function control(command)
  assert(c:write(command, "\n"):flush())
  assert(a:read("*l"):gsub("^%z", "") == "ack")
end
control("enable")
local n = 0
for i = 1, 100000 do
  n = n + i
end
control("disable")
assert(n == 5000050000)
