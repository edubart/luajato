-- evaluation
-- Original single-threaded workload sketches inspired by PARSEC. Inputs are
-- generated locally. These are not ports of the original benchmark programs.
local M = {}

-- Streamcluster. Collapse batches of points to weighted representatives.
-- Verify both mass and the first moments of each feature across all merges.
function M.streamcluster()
  local centers = {}
  local function bucket()
    return { n = 0, x = 0, y = 0, z = 0 }
  end
  for k = 1, 9 do
    centers[k] = { x = (k % 3) * 100, y = math.floor((k - 1) / 3) * 100, z = k * 13 }
  end
  local all = bucket()
  for batch = 1, 24 do
    local partial = {}
    for k = 1, #centers do
      partial[k] = bucket()
    end
    for i = 1, 180 do
      local label = (i * 37 + batch) % 9 + 1
      local x = (label % 3) * 100 + (i * 29 + batch * 7) % 35 - 17
      local y = math.floor((label - 1) / 3) * 100 + (i * 13 + batch) % 31 - 15
      local z = label * 13 + (i + batch * 17) % 27 - 13
      local best, mincost = nil, math.huge
      for j, c in ipairs(centers) do
        local dx, dy, dz = x - c.x, y - c.y, z - c.z
        local cost = dx * dx + dy * dy + dz * dz
        if cost < mincost then
          best, mincost = j, cost
        end
      end
      assert(best == label)
      local part = partial[best]
      part.x, part.y, part.z, part.n = part.x + x, part.y + y, part.z + z, part.n + 1
      all.x, all.y, all.z = all.x + x, all.y + y, all.z + z
    end
    for j, c in ipairs(centers) do
      local p = partial[j]
      local merged = c.merged or bucket()
      merged.x, merged.y, merged.z, merged.n =
        merged.x + p.x, merged.y + p.y, merged.z + p.z, merged.n + p.n
      c.x, c.y, c.z = merged.x / merged.n, merged.y / merged.n, merged.z / merged.n
      c.merged = merged
    end
  end
  local sum = 0
  for j, c in ipairs(centers) do
    local p = c.merged
    assert(p.n == 480)
    all.x, all.y, all.z = all.x - p.x, all.y - p.y, all.z - p.z
    sum = sum + j * (p.x + 3 * p.y + 7 * p.z)
  end
  assert(all.x == 0 and all.y == 0 and all.z == 0)
  return sum
end

-- Ferret-style content retrieval. Four spatial blocks each contribute an
-- eight-bin luminance descriptor. Rank exact and perturbed thumbnail matches.
local images = {}
for id = 1, 160 do
  local pixels = {}
  for y = 0, 15 do
    for x = 0, 15 do
      pixels[#pixels + 1] = (id * 17 + x * (id % 11) + y * (id % 7) + x * y) % 256
    end
  end
  images[id] = pixels
end
function M.image_similarity()
  local function describe(image)
    local histogram = {}
    for i = 1, 32 do
      histogram[i] = 0
    end
    for j, p in ipairs(image) do
      local x = (j - 1) % 16
      local region = math.floor((j - 1) / 128) * 2 + (x >= 8 and 1 or 0)
      local bin = region * 8 + math.floor(p / 32) + 1
      histogram[bin] = histogram[bin] + 1
    end
    local count = 0
    for _, n in ipairs(histogram) do
      count = count + n
    end
    assert(count == 256)
    return histogram
  end
  local features = {}
  for i, img in ipairs(images) do
    features[i] = describe(img)
  end
  local sum = 0
  for q = 1, 32 do
    local src = q * 13 % #images + 1
    local query = {}
    for k, pixel in ipairs(images[src]) do
      query[k] = math.min(255, pixel + (q % 2 == 0 and 0 or k % 3))
    end
    local descriptor = describe(query)
    local winner, distance = nil, math.huge
    for id, f in ipairs(features) do
      local cost = 0
      for i = 1, 32 do
        cost = cost + math.abs(f[i] - descriptor[i])
        if cost >= distance then
          break
        end
      end
      if cost < distance then
        winner, distance = id, cost
      end
    end
    if q % 2 == 0 then
      assert(distance == 0)
    end
    local check = 0
    for i = 1, 32 do
      check = check + math.abs(features[winner][i] - descriptor[i])
    end
    assert(check == distance and distance <= 64)
    sum = sum + winner * (distance + 1) * q
  end
  return sum
end

-- Freqmine-style frequent itemsets. Intersect vertical transaction lists
-- and prune supersets whose support cannot reach the minimum.
function M.frequent_itemsets()
  local postings = {}
  for item = 1, 24 do
    postings[item] = {}
  end
  local rows = {}
  for id = 1, 480 do
    local basket = {}
    for j = 1, 7 do
      local item = 1 + (j * j + id * 7 + j * math.floor(id / 5)) % 24
      if not basket[item] then
        basket[item] = true
        local ids = postings[item]
        ids[#ids + 1] = id
      end
    end
    rows[id] = basket
  end
  local function intersect(a, b)
    local out, i, j = {}, 1, 1
    while a[i] and b[j] do
      if a[i] == b[j] then
        out[#out + 1] = a[i]
        i = i + 1
        j = j + 1
      elseif a[i] < b[j] then
        i = i + 1
      else
        j = j + 1
      end
    end
    return out
  end
  local count, sum = 0, 0
  for a = 1, 22 do
    for b = a + 1, 23 do
      local ab = intersect(postings[a], postings[b])
      if #ab >= 20 then
        for c = b + 1, 24 do
          local abc = intersect(ab, postings[c])
          if #abc >= 20 then
            count = count + 1
            sum = sum + (a * 625 + b * 25 + c) * #abc
            if count % 7 == 1 then
              local n = 0
              for _, row in ipairs(rows) do
                if row[a] and row[b] and row[c] then
                  n = n + 1
                end
              end
              assert(n == #abc)
            end
          end
        end
      end
    end
  end
  assert(count > 0)
  return sum
end

-- Dedup-style batch encoding. Intern repeated records by content, run-length
-- encode their references and reconstruct the original byte stream.
local input = {}
for batch = 1, 160 do
  for n = 1, 35 do
    local value = string.format("station=%02d value=%04d\n", batch % 13, (n * n + batch) % 23)
    input[#input + 1] = value
    if n % 4 == 0 then
      input[#input + 1] = value
    end
  end
end
local stream = table.concat(input)
function M.record_dedup()
  local index, dict, runs = {}, {}, {}
  for record in stream:gmatch("[^\n]+\n") do
    local id = index[record]
    if not id then
      id = #dict + 1
      index[record], dict[id] = id, record
    end
    local prev = runs[#runs]
    if prev and prev[1] == id then
      prev[2] = prev[2] + 1
    else
      runs[#runs + 1] = { id, 1 }
    end
  end
  local output, total = {}, 0
  for i, r in ipairs(runs) do
    output[i] = dict[r[1]]:rep(r[2])
    total = total + r[1] * r[2] * i
  end
  assert(table.concat(output) == stream and #dict < #runs and #runs < #input)
  return total
end

-- European options over synthetic numeric inputs. Composite Simpson quadrature
-- evaluates the normal CDF without an engine-specific special function.
function M.black_scholes()
  local root = math.sqrt(2 * math.pi)
  local function cdf(z)
    local h = z / 24
    local s = 1 + math.exp(-0.5 * z * z)
    for i = 1, 23 do
      local v = i * h
      s = s + (i % 2 == 0 and 2 or 4) * math.exp(-0.5 * v * v)
    end
    return 0.5 + s * h / (3 * root)
  end
  local function price(s, k, r, sigma, t)
    local v = sigma * math.sqrt(t)
    local discount = k * math.exp(-r * t)
    local d = (math.log(s / k) + (r + 0.5 * sigma * sigma) * t) / v
    local call = s * cdf(d) - discount * cdf(d - v)
    local put = discount * cdf(v - d) - s * cdf(-d)
    assert(call >= 0 and put >= 0 and math.abs(call - put - s + discount) < 1e-8)
    return call, put
  end
  local c, p = price(100, 100, 0.05, 0.2, 1)
  assert(math.abs(c - 10.450584) < 0.00001 and math.abs(p - 5.573526) < 0.00001)
  local total = 0
  for i = 1, 880 do
    local call, put =
      price(88 + i % 25, 95 + i % 11, (i % 8 + 1) / 100, 0.18 + (i % 17) / 100, 0.5 + (i % 12) / 12)
    total = total + call * (i % 5 + 1) + put * (i % 7 + 1)
  end
  return string.format("%.4f", total)
end
return M
