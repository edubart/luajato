-- holdout
-- Earlier Computer Language Shootout tasks. The local fixtures keep file
-- and console speeds out of these timings. See CATALOG.md for provenance.
local M = {}
local lines, dictionary, words = {}, {}, {}
for i = 1, 2048 do
  words[i] = "term" .. i
  if i % 17 ~= 0 then
    dictionary[words[i]] = true
  end
  lines[i] = ("item %d\t%s\t%s\n"):format(i, words[i], words[i % 510 + 1])
end
local text = table.concat(lines)
function M.reversefile()
  local t = {}
  for line in text:gmatch("[^\n]*\n") do
    t[#t + 1] = line
  end
  for i = 1, #t / 2 do
    local j = #t + 1 - i
    t[i], t[j] = t[j], t[i]
  end
  local result = table.concat(t)
  assert(#result == #text and t[1] == lines[#lines] and t[#t] == lines[1])
  return #result, result
end
M.verify = {
  reversefile = function(s)
    local i = #lines
    for line in s:gmatch("[^\n]*\n") do
      assert(line == lines[i])
      i = i - 1
    end
    assert(i == 0)
  end,
}

function M.spellcheck()
  local missed = {}
  for word in text:gmatch("term%d+") do
    if not dictionary[word] then
      missed[#missed + 1] = word
    end
  end
  local sum = 0
  for i, w in ipairs(missed) do
    local id = tonumber(w:sub(5))
    assert(id % 17 == 0)
    sum = sum + i * id
  end
  return sum
end

function M.word_count()
  local n, w, c = 0, 0, 0
  for line in text:gmatch("[^\n]*\n") do
    n = n + 1
    c = c + #line
    for _ in line:gmatch("%S+") do
      w = w + 1
    end
  end
  assert(c == #text and n == #lines and w == 4 * n)
  return n + w + c
end

function M.hash_access()
  local t = {}
  for i = 1, 9000 do
    t[("%x"):format(i)] = i
  end
  local n, s = 0, 0
  for i = 9000, 1, -1 do
    local key = tostring(i)
    local hit = t[key]
    if hit then
      assert(hit == tonumber(key, 16))
      n, s = n + 1, s + hit
    end
  end
  return n .. "/" .. s
end

function M.merge_hashes()
  local t, u = {}, {}
  for i = 1, 2048 do
    t[words[i]] = i
  end
  for _ = 1, 12 do
    for k, v in pairs(t) do
      u[k] = (u[k] or 0) + v
    end
  end
  local sum = 0
  for k, v in pairs(u) do
    assert(v == 12 * t[k])
    sum = sum + v
  end
  return sum
end

function M.moments()
  local a = {}
  local sum = 0
  for token in text:gmatch("item (%d+)") do
    local n = tonumber(token)
    sum = sum + n
    a[#a + 1] = n
  end
  local n = #a
  local mean = sum / n
  local ad, v, sk, ku = 0, 0, 0, 0
  for _, x in ipairs(a) do
    local d = x - mean
    ad, v, sk, ku = ad + math.abs(d), v + d * d, sk + d * d * d, ku + d * d * d * d
  end
  v = v / (n - 1)
  assert(sk == 0 and mean == (n + 1) / 2 and v == n * (n + 1) / 12)
  return ("%.5f %.5f %.5f"):format(ad / n, math.sqrt(v), ku / (n * v * v) - 3)
end

-- Compose object methods through a two-level lookup chain.
local Toggle = {}
Toggle.__index = Toggle
function Toggle:activate()
  self.on = not self.on
  return self
end
function Toggle:value()
  return self.on
end
local Nth = setmetatable({}, Toggle)
Nth.__index = Nth
function Nth:activate()
  self.count = self.count + 1
  if self.count == self.interval then
    self.count = 0
    Toggle.activate(self)
  end
  return self
end
function M.method_calls()
  local a = setmetatable({ on = true }, Toggle)
  local b = setmetatable({ on = true, count = 0, interval = 3 }, Nth)
  local count = 0
  for i = 1, 24000 do
    if a:activate():value() then
      count = count + 1
    end
    if b:activate():value() then
      count = count + 3
    end
  end
  assert(count == 48000 and a.on and b.on)
  return count
end
function M.object_instantiation()
  local s = 0
  for i = 1, 10000 do
    local obj = setmetatable({ on = false, interval = i % 5 + 1, count = 0 }, Nth)
    if obj:activate():activate():value() then
      s = s + i
    end
  end
  assert(s == 9997000)
  return s
end

function M.exceptions()
  local low, high = 0, 0
  local function raise(n)
    error(n % 2 == 0 and "low" or "high", 0)
  end
  local function inner(n)
    local ok, v = pcall(raise, n)
    assert(not ok)
    if v == "low" then
      low = low + 1
    else
      error(v, 0)
    end
  end
  for i = 1, 3000 do
    local ok, v = pcall(inner, i)
    if not ok then
      assert(v == "high")
      high = high + 1
    end
  end
  assert(low == 1500 and high == 1500)
  return low + high
end
return M
