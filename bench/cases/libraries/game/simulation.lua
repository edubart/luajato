-- evaluation
local M = {}
local lume = require("lume")

function M.lume_event_bus()
  local score, unlocks, changes = 0, 0, 0
  local function increase(scale, points)
    score = score + scale * points
  end
  local event = lume.combine(
    lume.fn(increase, 3),
    lume.once(function()
      unlocks = unlocks + 1
    end),
    function()
      changes = changes + 1
    end
  )
  for i = 1, 1800 do
    event(i)
  end
  assert(changes == 1800 and unlocks == 1 and score == 3 * 1800 * 1801 / 2)
  return score
end

function M.lume_palette()
  local sum = 0
  for i = 1, 1200 do
    local key = i % 2 == 0 and "#ff8040" or "rgba(0,128,255,0.5)"
    local r, g, b, a = lume.color(key, 255)
    assert(g == 128 and (r == 255 and b == 64 and a == 255 or r == 0 and b == 255 and a == 127.5))
    local life = i % 101 / 100
    sum = sum + lume.round(lume.lerp(r, b, life) * a / 255)
  end
  return sum
end

function M.middleclass_rules()
  local class = require("middleclass")
  local Unit = class("Unit")
  function Unit:initialize(points)
    self.points = points
  end
  local Elite = class("Elite", Unit)
  local Tank = class("Tank", Elite)
  local Scout = class("Scout", Unit)
  function Scout:reward()
    return 1
  end
  local team = {}
  for i = 1, 240 do
    team[i] = (i % 3 == 0 and Scout or Tank)(i)
  end
  local sum = 0
  for stage = 1, 36 do
    -- Rebalance rewards on the base class. The scout override survives updates.
    function Unit:reward()
      return self.points * stage
    end
    local gained = 0
    for _, unit in ipairs(team) do
      gained = gained + unit:reward()
    end
    assert(gained == 80 + 19200 * stage)
    sum = sum + gained
  end
  return sum
end

function M.classic_projectiles()
  local Projectile = require("classic"):extend()
  Projectile:implement({
    move = function(p)
      p.x = p.x + p.vx
      p.ttl = p.ttl - 1
    end,
    expired = function(p)
      return p.ttl == 0
    end,
  })
  function Projectile:new(i)
    self.x = 0
    self.vx = i % 7 + 1
    self.ttl = i % 10 + 1
    self.origin = i
  end
  local active = {}
  local hits, travel = 0, 0
  for tick = 1, 100 do
    if tick <= 90 then
      for i = 1, 16 do
        lume.push(active, Projectile((tick - 1) * 16 + i))
      end
    end
    for k, p in lume.ripairs(active) do
      p:move()
      if p:expired() then
        assert(p.x == (p.origin % 10 + 1) * (p.origin % 7 + 1))
        hits = hits + 1
        travel = travel + p.x
        table.remove(active, k)
      end
    end
  end
  assert(#active == 0 and hits == 1440)
  return travel
end
return M
