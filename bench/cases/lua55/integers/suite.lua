-- train 55
local M = {}
local mask = 0xffffffff
function M.wide_multiply()
  local x = 7
  for i = 1, 50000 do
    x = x * 6364136223846793005 + i
  end
  return x
end
function M.signed_boundary()
  local s = 0
  for i = 1, 30000 do
    local x = math.maxinteger + i
    assert(x < 0)
    s = s + x
  end
  return s
end
function M.floor_division()
  local s = 0
  for i = -30000, 30000 do
    local d = i % 11 + 1
    s = s + i // d - (i % -d)
  end
  return s
end
function M.convert_exact()
  local s = 0
  for i = 1, 30000 do
    local v = math.tointeger(i * 0.25)
    if v then
      s = s + v
    end
  end
  return s
end
function M.unsigned_min()
  local x = -1
  for i = 1, 50000 do
    local v = i * 0x123456789abcde
    if math.ult(v, x) then
      x = v
    end
  end
  return x
end
function M.to_hex()
  local s = 0
  for i = 1, 5000 do
    local v = i * 0x789abcdef
    local hex = ("%016x"):format(v)
    assert(tonumber(hex, 16) == v)
    s = s + hex:byte(12)
  end
  return s
end
function M.rotate()
  local x = 17
  for i = 1, 50000 do
    x = ((x << 11) | (x >> 53)) ~ i
  end
  return x
end
function M.bit_scan()
  local s = 0
  for i = 1, 6000 do
    local v = i * 0x12345678
    while v ~= 0 do
      v = v & (v - 1)
      s = s + 1
    end
  end
  return s
end
function M.morton()
  local function space(x)
    x = (x | x << 8) & 0x00ff00ff
    x = (x | x << 4) & 0x0f0f0f0f
    x = (x | x << 2) & 0x33333333
    return (x | x << 1) & 0x55555555
  end
  local s = 0
  for i = 1, 16000 do
    s = s + (space(i) | space(65535 - i) << 1)
  end
  return s
end
function M.packed_color()
  local s = 0
  for i = 1, 40000 do
    local rgba = i * 7919 & mask
    local y = ((rgba >> 16 & 255) * 77 + (rgba >> 8 & 255) * 150 + (rgba & 255) * 29) >> 8
    s = s + y
  end
  return s
end
function M.bitset_sieve()
  local a, n = {}, 30000
  for i = 0, n >> 6 do
    a[i] = 0
  end
  local s = 0
  for i = 2, n do
    if a[i >> 6] & (1 << (i & 63)) == 0 then
      s = s + 1
      for j = i * i, n, i do
        a[j >> 6] = a[j >> 6] | (1 << (j & 63))
      end
    end
  end
  assert(s == 3245)
  return s
end
function M.bit_queens()
  local all = 1023
  local function visit(cols, l, r)
    if cols == all then
      return 1
    end
    local free = all & ~(cols | l | r)
    local n = 0
    while free ~= 0 do
      local b = free & -free
      free = free - b
      n = n + visit(cols | b, (l | b) << 1, (r | b) >> 1)
    end
    return n
  end
  local n = visit(0, 0, 0)
  assert(n == 724)
  return n
end
function M.wide_keys()
  local a = {}
  for i = 1, 5000 do
    a[0x20000000000000 + i] = i
  end
  local s = 0
  for i = 1, 5000 do
    s = s + a[0x20000000000000 + i]
  end
  return s
end
function M.random_range()
  local s = 0
  math.randomseed(42, 17)
  for i = 1, 30000 do
    s = s + math.random(-2000, 2000)
  end
  return s
end
return M
