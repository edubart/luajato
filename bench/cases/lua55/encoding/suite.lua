-- holdout 55
local M = {}
local text = ("São Paulo • € 3 東京 😀!"):rep(1000)
local row = string.pack("<I4i2df", 100000, -33, 0.125, 42.5)
local blob = row:rep(4096)
function M.codepoints()
  local s = 0
  for pos, c in utf8.codes(text) do
    s = s + pos + c
  end
  return s
end
function M.charpattern()
  local s = 0
  for c in text:gmatch(utf8.charpattern) do
    s = s + #c * utf8.codepoint(c)
  end
  return s
end
function M.offset()
  local i, s = 1, 0
  while i <= #text do
    s = s + utf8.codepoint(text, i)
    i = utf8.offset(text, 2, i)
  end
  return s
end
function M.validate()
  local s = 0
  for i = 1, 50 do
    s = s + utf8.len(text)
  end
  return s
end
function M.invalid()
  local s = 0
  for i = 1, 2000 do
    local n, p = utf8.len(text:sub(1, 30 + i % 25) .. "\255")
    assert(n == nil)
    s = s + p
  end
  return s
end
function M.build()
  local a = {}
  for i = 1, 8000 do
    a[i] = utf8.char(0x10000 + i, 65 + i % 26)
  end
  local s = table.concat(a)
  assert(utf8.len(s) == 16000)
  return #s
end
function M.unpack_records()
  local p, s = 1, 0
  while p <= #blob do
    local a, b, c, d
    a, b, c, d, p = string.unpack("<I4i2df", blob, p)
    s = s + a + b + c + d
  end
  return math.floor(s)
end
function M.pack_big_endian()
  local t = {}
  for i = 1, 4000 do
    t[i] = string.pack(">I2I4i8", i, i * 65539, -i)
  end
  local s = table.concat(t)
  return #s + string.unpack(">I2", s, -14)
end
function M.roundtrip_floats()
  local s = 0
  for i = 1, 5000 do
    local x = i / 3
    local y = string.unpack("<d", string.pack("<d", x))
    assert(x == y)
    s = s + y
  end
  return ("%.5f"):format(s)
end
function M.strings()
  local s = 0
  for i = 1, 5000 do
    local t = string.pack("s2z", "v" .. i, "record")
    local v, u, p = string.unpack("s2z", t)
    assert(p == #t + 1 and u == "record")
    s = s + #v
  end
  return s
end
function M.alignment()
  local s = 0
  for i = 1, 4000 do
    local buf = string.pack("!8bi4xd", i % 100, i, 0.5)
    assert(#buf == 24)
    local a, b, c = string.unpack("!8bi4xd", buf)
    s = s + a + b + c
  end
  return math.floor(s)
end
return M
