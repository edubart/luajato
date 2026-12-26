-- All variants replay the simulation fixtures and reference model. Isolate
-- method identity from the additional arithmetic done by the native classes.
local seed, arm, windows = ...
local state = tonumber(seed)
windows = tonumber(windows)
local function rand(k)
  state = state * 48271 % 2147483647
  return state % k + 1
end
package.path, package.cpath = "cases/libraries/game/_lib/?.lua", ""
local generate, native, check = dofile("sessions/scenarios.lua").simulation()
local class, lume = require("middleclass"), require("lume")
local Actor = class("Actor")
function Actor:initialize(i)
  self.x, self.v = i * 13, 1
end
function Actor:drive(a)
  self.v = lume.clamp(self.v + a, 0, 48)
end
local Courier, Truck = class("Courier", Actor), class("Truck", Actor)
if arm == "typed" then
  function Courier:drive(a)
    self.v = lume.clamp(self.v + a, 0, 48)
  end
  function Truck:drive(a)
    self.v = lume.clamp(self.v + a, 0, 48)
  end
end
local actors = {}
for i = 1, 320 do
  local C = (arm == "wide" or arm == "steady" or i <= 192) and Actor
    or i % 2 == 0 and Courier
    or Truck
  actors[i] = C(i)
end
assert((actors[193].drive ~= actors[1].drive) == (arm == "typed"))
assert(
  (getmetatable(actors[193]) ~= getmetatable(actors[1])) == (arm ~= "wide" and arm ~= "steady")
)
local function adjusted(q)
  local best, lead, speed, distance = -1, 0, 0, 0
  for i = 1, q.n do
    local obj = actors[i]
    local a = i % 7 == q.lane and -4 or q.a
    if i > 192 then
      a = i % 2 == 0 and a * 2 or a - 1
    end
    obj:drive(a)
    obj.x = obj.x + obj.v
    if obj.x > best then
      lead, best = i, obj.x
    end
    speed, distance = speed + obj.v, distance + obj.x
  end
  return ("%d:%d:%d:%d"):format(lead, best, speed, distance)
end
local request = (arm == "native" or arm == "nativebase") and native or adjusted
local phases, outputs, times = {}, {}, {}
for p = 1, 3 do
  local inputs = {}
  for i = 1, windows * 32 do
    inputs[i] = generate(rand, p)
  end
  phases[p] = inputs
end
for p = 1, 4 do
  outputs[p] = {}
end
local plan = (arm == "steady" or arm == "nativebase") and { 1, 1, 1, 1 } or { 1, 2, 3, 1 }
collectgarbage("collect")
local clock = os.clock
for p = 1, 4 do
  local input, out = phases[plan[p]], outputs[p]
  local start = clock()
  for i = 1, windows * 32 do
    out[i] = request(input[i])
  end
  times[p] = math.floor((clock() - start) * 1e6 + 0.5)
end
local digests = {}
for p = 1, 4 do
  local sum = 0
  for i, q in ipairs(phases[plan[p]]) do
    local got = outputs[p][i]
    assert(got == check(q), "incorrect simulation response")
    for j = 1, #got do
      sum = (sum * 131 + got:byte(j)) % 2147483647
    end
    sum = (sum * 131 + 257) % 2147483647
  end
  digests[p] = sum
end
print(table.concat(times, "\t"), table.concat(digests, ","))
