-- '%X' of string.format in loops ('intdigits', 'vformat'): the digits, widths and flags, negative
-- numbers, values that are no integers, and errors; beside '%x', whose digits differ
local fmt = string.format
local mini, maxi = math.mininteger, math.maxinteger
local ints = {0, 1, 9, 10, 15, 16, 171, 255, 256, 0xABCDEF, 0x123456789ABCDEF0, maxi, mini, -1, -255, mini + 1}

-- each format is a constant of its own loop; all results count
local function loops (t)
  local r, n = {}, #t
  local function add (s) r[#r + 1] = s end
  for i = 1, n do add(fmt("%X", t[i])) end
  for i = 1, n do add(fmt("%x", t[i])) end
  for i = 1, n do add(fmt("%02X", t[i])) end
  for i = 1, n do add(fmt("%2X", t[i])) end
  for i = 1, n do add(fmt("%-6X|", t[i])) end
  for i = 1, n do add(fmt("%08X", t[i])) end
  for i = 1, n do add(fmt("%0X", t[i])) end
  for i = 1, n do add(fmt("%99X", t[i])) end
  for i = 1, n do add(fmt("%-99X|", t[i])) end
  for i = 1, n do add(fmt("%%%02X%x %d%s", t[i], t[i], i, "X")) end
  -- for the library: other flags and precisions
  for i = 1, n do add(fmt("%#X", t[i])) end
  for i = 1, n do add(fmt("%.5X", t[i])) end
  for i = 1, n do add(fmt("%-05X|", t[i])) end
  return table.concat(r, " ")
end
local first = loops(ints)
for _ = 1, 150 do assert(loops(ints) == first) end
print(first)

-- floats with an integer value and strings of numbers, then others: errors, as in the library
local function hex (a, n)
  local s
  for _ = 1, n do s = fmt("%04X", a) end
  return s
end
for _ = 1, 100 do hex(255, 3) end
for _, a in ipairs{255.0, -1.0, -0.0, 2^53, "255", "0xff", " 16 ", "1e2", 3.5, 2^63, -2^63, 1/0, 0/0, "x", "1.5", true, {}, print} do
  print(pcall(hex, a, 3))
end
print(pcall(hex, nil, 3))
print(hex(48879, 5))

-- wrong formats with it, and an argument that is missing
for _, f in ipairs{"%100X", "%lX", "%X %X", "%.123X", "%+X", "% X", "%"} do
  print(f, pcall(function () local s for _ = 1, 40 do s = fmt(f, 255) end return s end))
end

-- the usual use: bytes of a text
local function escape (s)
  return (s:gsub("[^%w]", function (c) return ("%%%02X"):format(c:byte()) end))
end
for _ = 1, 100 do escape("a b") end
print(escape("a b/\0\xff\n~z"))
