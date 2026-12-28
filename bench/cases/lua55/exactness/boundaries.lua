-- evaluation 55
-- The suite targets Lua's standard int64 and double configuration.
local M = {}
local min, max = math.mininteger, math.maxinteger
local base = 1 << 53

function M.mixed_comparison()
  -- A float and an integer can compare equal at a representable boundary.
  -- One integer step later, converting both operands to double loses data.
  local s = 0
  for i = 1, 12000 do
    local x = base + 4 * i
    local f = x + 0.0
    assert(f == x and f < x + 1 and x - 1 < f and x + 1 ~= f)
    if x + 1 <= f + 2.0 and f <= x then
      s = s + i
    end
  end
  assert(s == 72006000)
  return s
end

function M.integer_key_alias()
  local map = {}
  for i = 1, 4096 do
    local k = base + 2 * i
    map[k + 0.0] = i
    map[k + 1] = -i
  end
  local s = 0
  for k, v in pairs(map) do
    assert(math.type(k) == "integer" and k - base == 2 * math.abs(v) + (v < 0 and 1 or 0))
    s = s + math.abs(v)
  end
  assert(s == 4096 * 4097)
  return s
end

function M.signed_zero()
  local s = 0
  for i = 1, 15000 do
    local x = i % 3 == 0 and -1.0 or 1.0
    local zero = x / math.huge
    assert(zero == 0 and math.type(zero) == "float")
    if 1 / zero < 0 then
      s = s + 1
    end
  end
  assert(s == 5000)
  return s
end

function M.unordered_values()
  local count, sum = 0, 0
  for i = 1, 16384 do
    local v = (i % 32 == 0 and 0.0 or i) / (i % 32)
    if v ~= v then
      assert(not (v >= 0) and not (v < 0) and not (0 <= v) and not (0 > v))
      count = count + 1
    else
      assert(v > 0)
      sum = sum + math.floor(v)
    end
  end
  assert(count == 512)
  return sum
end

function M.extreme_trip_count()
  -- No final increment can wrap the for loop back into its valid range.
  local total = 0
  for i = 1, 1024 do
    local delta = i % 45
    local count = 0
    for x = max - delta, max, 3 do
      assert(count < 16 and x > 0)
      count = count + 1
      total = total + (max - x)
    end
    for x = min + delta, min, -3 do
      assert(count > 0 and x < 0)
      count = count - 1
      total = total + (x - min)
    end
    assert(count == 0)
  end
  return total
end

function M.division_overflow()
  local s = 0
  for i = 1, 16000 do
    local x = min + (i % 64)
    local q, r = x // -1, x % -1
    assert(r == 0 and q + x == 0 and math.type(q) == "integer")
    if i % 64 == 0 then
      assert(q == min)
    else
      assert(q > 0)
    end
    s = s + (q & 255)
  end
  return s
end

function M.mixed_remainder()
  local s = 0
  for i = 1, 16384 do
    local a = i % 2 == 0 and 17 or 17.0
    local b = i % 3 == 0 and -5 or 5
    local q, r = a // b, a % b
    assert(math.type(q) == math.type(a) and math.type(r) == math.type(a))
    assert(q * b + r == a and math.abs(r) < 5 and (r < 0) == (b < 0))
    s = s + math.tointeger(q - r)
  end
  return s
end

function M.shift_width()
  local n, s = 0, 0
  for i = 1, 16384 do
    local offset = i % 145 - 72
    local v = (i % 127) + 1
    local shifted = v << offset
    assert(shifted == v >> -offset)
    if math.abs(offset) >= 64 then
      assert(shifted == 0)
      n = n + 1
    elseif offset >= 0 and offset < 56 then
      assert(shifted >> offset == v)
    elseif offset < 0 and offset >= -7 then
      assert(shifted == math.floor(v / 2 ^ -offset))
    end
    s = s + (shifted & 0xffff)
  end
  assert(n > 2000)
  return s
end

function M.decimal_limits()
  local s = 0
  for i = 1, 1800 do
    local x = max - i
    local text = tostring(x)
    local y = tonumber(text)
    local z = tonumber(text .. ".0")
    assert(math.type(y) == "integer" and y == x and math.type(z) == "float")
    if y == z then
      s = s + i
    end
  end
  -- In this interval between powers of two, binary64 spacing is 1024.
  assert(s == 1023)
  return s
end

function M.for_limit_coercion()
  local total = 0
  for i = 1, 1200 do
    local m = i % 47
    local sum = 0
    for k = 1, m + 0.5 do
      sum = sum + k
    end
    assert(math.type(sum) == "integer" and sum == m * (m + 1) // 2)
    local diff = sum
    for k = m, 0.5, -1 do
      diff = diff - k
    end
    assert(diff == 0)
    total = total + sum
  end
  return total
end
return M
