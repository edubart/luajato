-- A game world: entities of six kinds with own methods, a grid of cells for neighbours, births and deaths,
-- weather that changes the rules.  SIZE is ticks.  Objects of many classes at one call, changing over time.
local SIZE = 1300
local seed = 7
local function rnd() seed = (seed * 16807) % 2147483647; return seed / 2147483647 end
local floor, sqrt, sin = math.floor, math.sqrt, math.sin
local W, CELL = 1000, 25
local NC = W / CELL
local grid = {}
for i = 1, NC * NC do grid[i] = { n = 0 } end
local function cellof(x, y) return floor(x / CELL) * NC + floor(y / CELL) + 1 end
local Entity = {}; Entity.__index = Entity
local function class(base) local c = setmetatable({}, { __index = base }); c.__index = c; return c end
function Entity:move(dt)
  local x, y = self.x + self.vx * dt, self.y + self.vy * dt
  if x < 0 then x = -x; self.vx = -self.vx elseif x >= W then x = 2 * W - x - 1e-9; self.vx = -self.vx end
  if y < 0 then y = -y; self.vy = -self.vy elseif y >= W then y = 2 * W - y - 1e-9; self.vy = -self.vy end
  self.x, self.y = x, y
end
function Entity:update(dt) self:move(dt); self.energy = self.energy - dt * 0.1 end
function Entity:touch(other) end
local Plant, Rabbit, Fox, Bird, Stone, Cloud = class(Entity), class(Entity), class(Entity), class(Entity), class(Entity), class(Entity)
function Plant:update(dt) self.energy = self.energy + dt * self.world.sun end
function Stone:update(dt) end
function Cloud:update(dt) self:move(dt); self.energy = 10; self.wet = (self.wet or 0) + sin(self.x * 0.01) * dt end
function Rabbit:touch(o) if o.kind == "plant" and o.energy > 1 then self.energy = self.energy + 1; o.energy = o.energy - 1 end end
function Fox:touch(o) if o.kind == "rabbit" and self.energy < 20 then self.energy = self.energy + o.energy * 0.5; o.energy = -1 end end
function Bird:update(dt) self.vx = self.vx + (rnd() - 0.5) * dt; Entity.update(self, dt) end
function Bird:touch(o) if o.kind == "bird" then self.vx = self.vx * 0.9 + o.vx * 0.1; self.vy = self.vy * 0.9 + o.vy * 0.1 end end
local kinds = { plant = Plant, rabbit = Rabbit, fox = Fox, bird = Bird, stone = Stone, cloud = Cloud }
local names = { "plant", "rabbit", "fox", "bird", "stone", "cloud" }
local world = { sun = 1, list = {}, born = 0, died = 0 }
local function spawn(kind)
  local e = setmetatable({ kind = kind, x = rnd() * W, y = rnd() * W, vx = rnd() * 20 - 10, vy = rnd() * 20 - 10,
    energy = 5 + rnd() * 10, world = world }, kinds[kind])
  world.list[#world.list + 1] = e; world.born = world.born + 1
end
for i = 1, 12000 do spawn(names[i % 6 + 1]) end
local contacts, checksum = 0, 0
for tick = 1, SIZE do
  if tick % 60 == 0 then world.sun = world.sun == 1 and 0.2 or 1 end
  for i = 1, #grid do grid[i].n = 0 end
  local list = world.list
  for i = 1, #list do
    local e = list[i]; e:update(0.1)
    local c = grid[cellof(e.x, e.y)]; local n = c.n + 1; c.n = n; c[n] = e
  end
  for i = 1, #grid do
    local c = grid[i]
    for a = 1, c.n - 1 do
      local e = c[a]
      for b = a + 1, c.n do
        local o = c[b]; local dx, dy = e.x - o.x, e.y - o.y; local d = dx * dx + dy * dy
        if d < 36 then e:touch(o); o:touch(e); contacts = contacts + 1; checksum = (checksum + sqrt(d)) % 1e6 end
      end
    end
  end
  local k, dead = 0, 0
  for i = 1, #list do local e = list[i]; if e.energy > 0 then k = k + 1; list[k] = e else dead = dead + 1 end end
  for i = #list, k + 1, -1 do list[i] = nil end
  world.died = world.died + dead
  for i = 1, dead do spawn(names[floor(rnd() * 6) + 1]) end
end
local answer = table.concat({ contacts, world.born, world.died, ("%.6f"):format(checksum) }, " ")
assert(answer == "11570543 17552 5552 670055.377284", answer)
