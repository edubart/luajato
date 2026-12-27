-- evaluation
-- train: middleclass_inheritance
local M = {}
local lume = require("lume")
local class = require("middleclass")
local Base = class("Sprite")
function Base:initialize(x)
  self.x = x
end
function Base:update(dt)
  self.x = self.x + dt
end
local Slow = class("Slow", Base)
function Slow:update(dt)
  self.x = self.x + dt * 0.5
end
function M.middleclass_dispatch()
  local t, s = {}, 0
  for i = 1, 500 do
    t[i] = (i % 3 == 0 and Slow or Base)(i)
  end
  for j = 1, 80 do
    for _, v in ipairs(t) do
      v:update(j)
    end
  end
  for _, v in ipairs(t) do
    s = s + v.x
  end
  return math.floor(s)
end
function M.middleclass_inheritance()
  local n = 0
  for i = 1, 3000 do
    local obj = Slow(i)
    if obj:isInstanceOf(Base) and obj:isInstanceOf(Slow) then
      n = n + obj.x
    end
  end
  return n
end
function M.middleclass_mixin()
  local s = 0
  for i = 1, 100 do
    local C = class("C" .. i, Slow):include({
      hit = function(self, x)
        self.x = self.x - x
      end,
    })
    local v = C(i)
    v:hit(3)
    s = s + v.x
  end
  return s
end
function M.classic_objects()
  local V = require("classic"):extend()
  function V:new(x, y)
    self.x = x
    self.y = y
  end
  function V:__add(b)
    return V(self.x + b.x, self.y + b.y)
  end
  local v = V(0, 0)
  for i = 1, 5000 do
    v = v + V(i, i % 11)
  end
  return v.x + v.y
end
function M.classic_subtype()
  local A = require("classic"):extend()
  local B = A:extend()
  local C = B:extend()
  local s = 0
  for i = 1, 6000 do
    if (i % 2 == 0 and A or C)():is(B) then
      s = s + i
    end
  end
  return s
end
function M.lume_motion()
  local x, y = 0, 0
  for i = 1, 8000 do
    local dx, dy = lume.vector(i * 0.001, 3)
    x = lume.lerp(x, dx, 0.25)
    y = lume.smooth(y, dy, 0.5)
  end
  return ("%.7f %.7f"):format(x, y)
end
function M.lume_inventory()
  local a = {}
  for i = 1, 5000 do
    a[i] = i % 277
  end
  return lume
    .chain(a)
    :unique()
    :filter(function(x)
      return x % 3 ~= 0
    end)
    :map(function(x)
      return x * x
    end)
    :reduce(function(x, y)
      return x + y
    end)
    :result()
end
function M.lume_dialogue()
  local msg = "Use {tool} to open a locked door and pick up {n} coins."
  local s = 0
  for i = 1, 600 do
    s = s + #lume.wordwrap(lume.format(msg, { tool = "key", n = i }), 23)
  end
  return s
end
function M.lume_save()
  local t = {}
  for i = 1, 500 do
    t[i] = { x = i, name = "slot" .. i }
  end
  local s = lume.serialize(t)
  local b = lume.deserialize(s)
  assert(b[123].name == "slot123")
  return #s + #b
end
function M.lume_cache()
  local f = lume.memoize(function(x)
    return x * x - x
  end)
  local s = 0
  for i = 1, 8000 do
    s = s + f(i % 500)
  end
  return s
end
return M
