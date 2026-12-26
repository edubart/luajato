-- train
local M = {}
local bytes = ("abcdefghijklmno\0"):rep(4096)
local words = {}
for i = 1, 3000 do
  words[i] = "item-" .. i
end
function M.byte_scan()
  local s = 0
  for i = 1, #bytes do
    s = s + bytes:byte(i)
  end
  return s
end
function M.byte_tuple()
  local s = 0
  for i = 1, #bytes, 4 do
    local a, b, c, d = bytes:byte(i, i + 3)
    s = s + a * b + c * d
  end
  return s
end
function M.char_tuple()
  local a = {}
  for i = 1, 5000 do
    a[i] = string.char(i % 256, i % 128, i % 64, 0)
  end
  local s = table.concat(a)
  return #s + s:byte(987)
end
function M.slice()
  local s = 0
  for i = 1, 7000 do
    local w = bytes:sub(i, i + 8)
    s = s + w:byte(2)
  end
  return s
end
function M.long_slice()
  local s = 0
  for i = 1, 3000 do
    local w = bytes:sub(i, i + 511)
    s = s + w:byte(512)
  end
  return s
end
function M.format_integer()
  local s = 0
  for i = 1, 7000 do
    local x = ("%05d:%08x"):format(i, i * 1879)
    s = s + x:byte(-1)
  end
  return s
end
function M.format_float()
  local s = 0
  for i = 1, 3000 do
    local x = ("%.5f / %.3e"):format(i / 100, i / 17)
    s = s + #x + x:byte(5)
  end
  return s
end
function M.numeric_parse()
  local s = 0
  for i = 1, 5000 do
    s = s + tonumber(i .. "e2")
  end
  return math.floor(s)
end
function M.radix_parse()
  local s = 0
  for i = 1, 5000 do
    s = s + tonumber("ab" .. i, 16)
  end
  return s
end
function M.join()
  local s = 0
  for i = 1, 20 do
    local text = table.concat(words, ",", i, 3000 - i)
    s = s + #text
  end
  return s
end
function M.append()
  local s = ""
  for i = 1, 1400 do
    s = s .. words[i]
  end
  return #s, s
end
M.verify = {
  append = function(s)
    assert(s == table.concat(words, "", 1, 1400))
  end,
}
-- Vary the input on every turn, preventing hoisting of the whole operation.
local samples = {}
for i = 1, 20 do
  samples[i] = bytes:sub(i, i + 32000) .. words[i]
end
function M.case_fold()
  local s = 0
  for i = 1, 20 do
    local u = samples[i]:upper()
    assert(u:lower() == samples[i])
    s = s + u:byte(i)
  end
  return s
end
function M.reverse()
  local s = 0
  for i = 1, 20 do
    local u = samples[i]:reverse()
    s = s + u:byte(i)
  end
  return s
end
function M.suffix_compare()
  local a, b = {}, {}
  local prefix = ("abc"):rep(35)
  for i = 1, 3000 do
    a[i] = prefix .. i
    b[i] = prefix .. (i + i % 2)
  end
  local s = 0
  for i, x in ipairs(a) do
    if x == b[i] then
      s = s + i
    end
  end
  return s
end
return M
