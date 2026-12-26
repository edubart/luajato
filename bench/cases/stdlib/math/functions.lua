-- train
local M = {}
local function out(x)
  return ("%.6f"):format(x)
end
function M.trig()
  local s = 0
  for i = 1, 18000 do
    s = s + math.sin(i / 7) * math.cos(i / 17)
  end
  return out(s)
end
function M.hyperbolic()
  local s = 0
  for i = 1, 15000 do
    local v = math.exp(i / 15000)
    s = s + (v - 1 / v) * 0.5
  end
  return out(s)
end
function M.polar()
  local s = 0
  for i = 1, 24000 do
    s = s + math.atan(i / 24000)
  end
  return out(s)
end
function M.inverse()
  local s = 0
  for i = 1, 15000 do
    s = s + math.acos(i / 15000) - math.asin(i / 30000)
  end
  return out(s)
end
function M.split_fraction()
  local s = 0
  for i = 1, 28000 do
    local a, b = math.modf(i / 13)
    s = s + a * b
  end
  return out(s)
end
function M.hypotenuse()
  local s = 0
  for i = 1, 22000 do
    local x, y = i % 31, i % 13
    s = s + math.sqrt(x * x + y * y)
  end
  return out(s)
end
function M.log_bins()
  local bins = {}
  for i = 1, 30000 do
    local k = math.floor(math.log(i))
    bins[k] = (bins[k] or 0) + 1
  end
  local s = 0
  for k, v in pairs(bins) do
    s = s + k * v
  end
  return s
end
function M.fmod()
  local s = 0
  for i = 1, 25000 do
    s = s + math.fmod(i * 0.125 - 777, 3.75)
  end
  return out(s)
end
function M.powers()
  local s = 0
  for i = 1, 12000 do
    s = s + (i / 12000) ^ 1.75
  end
  return out(s)
end
function M.clamp()
  local s = 0
  for i = 1, 30000 do
    s = s + math.max(-5, math.min(5, i % 29 - 15))
  end
  return s
end
return M
