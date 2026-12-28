-- evaluation
local M = {}
local a = {}
for i = 1, 4096 do
  a[i] = ((i * 5939) % 6563) / 6563
end
local function out(x)
  return ("%.8f"):format(x)
end
function M.welford()
  local m, s = 0, 0
  for i, x in ipairs(a) do
    local d = x - m
    m = m + d / i
    s = s + d * (x - m)
  end
  return out(s / (#a - 1))
end
function M.kahan()
  local sum, c = 0, 0
  for i = 1, 50000 do
    local y = 1 / i - c
    local t = sum + y
    c = (t - sum) - y
    sum = t
  end
  return out(sum)
end
function M.regression()
  local xy, x, y, xx = 0, 0, 0, 0
  for i, v in ipairs(a) do
    local w = 3 * v + a[#a + 1 - i]
    xy = xy + v * w
    xx = xx + v * v
    x = x + v
    y = y + w
  end
  return out((xy - x * y / #a) / (xx - x * x / #a))
end
function M.autocorrelation()
  local r = 0
  for lag = 1, 25 do
    local s = 0
    for i = 1, #a - lag do
      s = s + (a[i] - 0.5) * (a[i + lag] - 0.5)
    end
    r = r + s / (#a - lag)
  end
  return out(r)
end
function M.moving_average()
  local t, s, k = {}, 0, 1
  local total = 0
  for i = 1, 50000 do
    local x = a[i % 4096 + 1]
    s = s + x - (t[k] or 0)
    t[k] = x
    k = k % 64 + 1
    total = total + s / 64
  end
  return out(total)
end
function M.reservoir()
  local sample = {}
  local state = 3
  for i = 1, 50000 do
    state = state * 16807 % 2147483647
    local j = state % i + 1
    if i <= 256 then
      sample[i] = i
    elseif j <= 256 then
      sample[j] = i
    end
  end
  local s = 0
  for i, x in ipairs(sample) do
    s = s + i * x
  end
  return s
end
function M.kmeans_1d()
  local centers = { 0.1, 0.3, 0.8 }
  for j = 1, 8 do
    local total, n = { 0, 0, 0 }, { 0, 0, 0 }
    for _, v in ipairs(a) do
      local k = 1
      for c = 2, 3 do
        if math.abs(v - centers[c]) < math.abs(v - centers[k]) then
          k = c
        end
      end
      total[k] = total[k] + v
      n[k] = n[k] + 1
    end
    for i = 1, 3 do
      centers[i] = total[i] / n[i]
    end
  end
  return out(centers[1] + 2 * centers[2] + 3 * centers[3])
end
return M
