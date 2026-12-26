-- train
-- Workload ideas adapted from pyperformance.
local M = {}
local function copy(obj, memo)
  if type(obj) ~= "table" then
    return obj
  end
  if memo[obj] then
    return memo[obj]
  end
  local t = {}
  memo[obj] = t
  for k, v in pairs(obj) do
    t[copy(k, memo)] = copy(v, memo)
  end
  return t
end
local data = { shared = { mode = "point" } }
for i = 1, 420 do
  data[i] = { id = i, owner = data, props = data.shared, values = { i, i * i } }
end
function M.deepcopy()
  local result = copy(data, {})
  assert(result ~= data and result.shared ~= data.shared)
  local sum = 0
  for i, p in ipairs(result) do
    assert(p.owner == result and p.props == result.shared and p.values ~= data[i].values)
    sum = sum + p.id * p.values[2]
  end
  return sum
end

local Point = {}
Point.__index = Point
function Point:normalize()
  local norm = math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2)
  self.x, self.y, self.z = self.x / norm, self.y / norm, self.z / norm
end
function Point:max(other)
  self.x = math.max(self.x, other.x)
  self.y = math.max(self.y, other.y)
  self.z = math.max(self.z, other.z)
end
function M.float_points()
  local points = {}
  for i = 1, 2100 do
    local t = i * 0.02
    points[i] = setmetatable({ x = math.sin(t), y = math.cos(t) * 2, z = t / 10 - 2 }, Point)
  end
  local best = setmetatable({ x = -1, y = -1, z = -1 }, Point)
  local checksum = 0
  for i, p in ipairs(points) do
    p:normalize()
    assert(math.abs(p.x ^ 2 + p.y ^ 2 + p.z ^ 2 - 1) < 1e-10)
    best:max(p)
    checksum = checksum + i * p.x
  end
  return ("%.6f %.6f %.6f %.4f"):format(best.x, best.y, best.z, checksum)
end

function M.chaos_game()
  -- Iterated affine maps onto the three sub-triangles of a Sierpinski gasket.
  local points = { { 0, 0 }, { 128, 0 }, { 64, 112 } }
  local x, y, seed = 0, 0, 317
  local occupied = {}
  local count, sum = 0, 0
  for i = 1, 14000 do
    seed = seed * 16807 % 2147483647
    local p = points[(seed % 3) + 1]
    x, y = (x + p[1]) / 2, (y + p[2]) / 2
    local cell = math.floor(x) + math.floor(y) * 129
    if not occupied[cell] then
      count = count + 1
      occupied[cell] = true
      sum = sum + cell
    end
  end
  assert(count > 1000 and count < 5000)
  return sum
end

-- Telephone billing in integer ten-thousandths. Round each tax separately.
local function nearest_even(value, scale)
  local n = math.floor(value / scale)
  local rem = value - n * scale
  if rem * 2 > scale or (rem * 2 == scale and n % 2 == 1) then
    n = n + 1
  end
  return n
end
function M.telco()
  local gross, taxes, net = 0, 0, 0
  for i = 1, 8500 do
    local duration = i * 113 % 3601
    local long = i % 3 == 0
    local price = nearest_even(duration * (long and 89 or 27), 100)
    local tax = math.floor(price * 675 / 10000)
    if long then
      tax = tax + math.floor(price * 341 / 10000)
    end
    gross, taxes, net = gross + price + tax, taxes + tax, net + price
  end
  assert(net + taxes == gross and nearest_even(25, 10) == 2 and nearest_even(35, 10) == 4)
  return gross
end

function M.logging()
  local listeners = { { level = 2, records = {} }, { level = 4, records = {} } }
  local function log(level, format, ...)
    if level < 2 then
      return
    end
    local msg
    for _, sink in ipairs(listeners) do
      if level >= sink.level then
        msg = msg or format:format(...)
        sink.records[#sink.records + 1] = msg
      end
    end
  end
  for i = 1, 2000 do
    log(i % 5, "record %04d from shard %02d", i, i % 19)
  end
  assert(#listeners[1].records == 1200 and #listeners[2].records == 400)
  local s = 0
  for i, msg in ipairs(listeners[2].records) do
    assert(msg == listeners[1].records[3 * i])
    s = s + tonumber(msg:sub(8, 11))
  end
  return s
end

function M.mdp_battle()
  -- Solve the acyclic decision graph by increasing enemy health. Each
  -- action does positive damage, so all successor values are available.
  local moves = { { 1, 2, 7 }, { 2, 3, 4 }, { 1, 1, 9 }, { 3, 3, 3 } }
  local steps = { [0] = 0 }
  local policy = {}
  for health = 1, 2200 do
    local best = math.huge
    for i, attack in ipairs(moves) do
      local cost = 0
      for _, damage in ipairs(attack) do
        cost = cost + (steps[health - damage] or 0)
      end
      cost = 1 + cost / #attack
      if cost < best then
        best, policy[health] = cost, i
      end
    end
    assert(best >= steps[health - 1] and best <= health)
    steps[health] = best
  end
  assert(policy[3] == 4 and policy[2200] == 3)
  return ("%.5f %.5f %.5f"):format(steps[11], steps[125], steps[2200])
end
return M
