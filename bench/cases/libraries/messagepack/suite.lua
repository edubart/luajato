-- train 55
local M = {}
local mp = require("MessagePack")
local rows = {}
for i = 1, 1024 do
  rows[i] = { i, "key" .. i, i * 0.125, i % 3 == 0, -i * 10000 }
end
local bytes = mp.pack(rows)
function M.pack()
  local s = mp.pack(rows)
  assert(s == bytes)
  return #s
end
function M.unpack()
  local t = mp.unpack(bytes)
  local s = 0
  for i, r in ipairs(t) do
    assert(r[2] == rows[i][2])
    s = s + r[1] + r[3] + r[5]
  end
  return math.floor(s)
end
function M.stream()
  local s = 0
  for pos, v in mp.unpacker(mp.pack(rows[10]):rep(2000)) do
    s = s + v[5] + pos
  end
  return s
end
function M.integer_widths()
  local a = {}
  for i = 1, 4096 do
    a[i] = (1 << (i % 63)) - i
  end
  local buf = mp.pack(a)
  local b = mp.unpack(buf)
  for i, x in ipairs(a) do
    assert(x == b[i])
  end
  return #buf
end
return M
