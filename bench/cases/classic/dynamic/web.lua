-- train
-- JetStream, SunSpider and Octane families. Deterministic in-memory inputs.
local M = {}

local tags = {}
for i = 1, 550 do
  tags[i] = { label = "topic-" .. i, hits = i * 53 % 557 }
end
function M.tag_cloud()
  local ranked, out = {}, {}
  for i, item in ipairs(tags) do
    ranked[i] = item
  end
  table.sort(ranked, function(a, b)
    return a.hits > b.hits
  end)
  local top = ranked[1].hits
  for i, t in ipairs(ranked) do
    if i > 1 then
      assert(ranked[i - 1].hits > t.hits)
    end
    local size = 10 + math.floor(24 * math.sqrt(t.hits / top))
    out[i] = ('<a href="/%s" style="font-size:%dpx">%s</a>'):format(t.label, size, t.label)
  end
  local html = table.concat(out, " ")
  local total, s = 0, 0
  for id, size in html:gmatch('/topic%-(%d+)" style="font%-size:(%d+)px"') do
    total = total + 1
    assert(ranked[total].label == "topic-" .. id)
    s = s + id * size
  end
  assert(total == #tags)
  return s
end

local dictionary =
  { "local", "function", "return", "end", "if", "then", "else", "object", "value", "key" }
local packed = ("2 lookup(8,10) 5 8[10] 6 3 8[10] 7 3 nil 4 4\n"):rep(190)
function M.unpack_code()
  local count = 0
  local result = packed:gsub("%d+", function(index)
    count = count + 1
    return dictionary[tonumber(index)]
  end)
  local expected =
    "function lookup(object,key) if object[key] then return object[key] else return nil end end\n"
  assert(result == expected:rep(190))
  return count
end

local names = {}
for i = 1, 500 do
  names[i] = i % 5 == 0 and ("missing@" .. i) or (
      "name."
      .. i
      .. "@server"
      .. (i % 7)
      .. ".example.org"
    )
end
local input = table.concat(names, "\n")
function M.addresses()
  local count, sum = 0, 0
  for user, domain in input:gmatch("([%w%.]+)@([%w]+%.example%.org)") do
    local id = tonumber(user:sub(6))
    assert(id % 5 ~= 0 and domain == "server" .. (id % 7) .. ".example.org")
    count, sum = count + 1, sum + id
  end
  assert(count == 400)
  return sum
end

-- A small projection method on a collocated grid. Advect velocities along
-- characteristics, solve for pressure, remove pressure gradients.
local n = 23
local function field()
  local v = {}
  for i = 0, n * n + 2 * n + 1 do
    v[i] = 0
  end
  return v
end
local function clamp(x)
  return math.max(1, math.min(n - 1, x))
end
local function sample(f, k, fx, fy)
  local top = f[k] * (1 - fx) + f[k + 1] * fx
  local bottom = f[k + n] * (1 - fx) + f[k + n + 1] * fx
  return top * (1 - fy) + bottom * fy
end
function M.navier_stokes()
  local u, v = field(), field()
  for i = n * 10 + 8, n * 10 + 14 do
    u[i], v[i] = 0.8, -0.45
  end
  local initial = 7 * (0.8 ^ 2 + 0.45 ^ 2)
  for step = 1, 5 do
    local a, b, div, p = field(), field(), field(), field()
    for i = 2, n - 1 do
      for j = 2, n - 1 do
        local k = i * n + j
        local x, y = clamp(j - 0.2 * u[k]), clamp(i - 0.2 * v[k])
        local ix, iy = math.floor(x), math.floor(y)
        local pos = iy * n + ix
        a[k] = sample(u, pos, x - ix, y - iy)
        b[k] = sample(v, pos, x - ix, y - iy)
      end
    end
    for i = 2, n - 1 do
      for j = 2, n - 1 do
        local k = i * n + j
        div[k] = 0.5 * (a[k + 1] - a[k - 1] + b[k + n] - b[k - n])
      end
    end
    for pass = 1, 8 do
      for i = 2, n - 1 do
        for j = 2, n - 1 do
          local k = i * n + j
          p[k] = (p[k + 1] + p[k - 1] + p[k + n] + p[k - n] - div[k]) / 4
        end
      end
    end
    for i = 2, n - 1 do
      for j = 2, n - 1 do
        local k = i * n + j
        u[k] = a[k] - 0.5 * (p[k + 1] - p[k - 1])
        v[k] = b[k] - 0.5 * (p[k + n] - p[k - n])
      end
    end
  end
  local energy, s = 0, 0
  for i = 1, #u do
    energy = energy + u[i] ^ 2 + v[i] ^ 2
    s = s + i * (u[i] - v[i])
  end
  assert(energy > 0 and energy < initial)
  return ("%.6f %.6f"):format(energy, s)
end

return M
