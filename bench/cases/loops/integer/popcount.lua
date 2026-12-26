-- train 55 loop
-- bit counts and a table-driven checksum
local tab = {}
for i = 0, 255 do
  local c = i
  for k = 1, 8 do c = (c & 1) ~= 0 and (0xEDB88320 ~ (c >> 1)) or (c >> 1) end
  tab[i] = c
end
local function run(n)
  local crc, bits = 0xFFFFFFFF, 0
  for i = 1, n do
    crc = tab[(crc ~ i) & 0xFF] ~ (crc >> 8)
    local v = crc
    v = v - ((v >> 1) & 0x55555555)
    v = (v & 0x33333333) + ((v >> 2) & 0x33333333)
    v = (v + (v >> 4)) & 0x0F0F0F0F
    bits = bits + ((v * 0x01010101) & 0xFFFFFFFF) // 16777216
  end
  return (crc ~ 0xFFFFFFFF) .. " " .. bits
end
print(run(400000))
