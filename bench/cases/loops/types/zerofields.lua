-- train loop
-- records whose fields start as integers, become floats at different times
local B = {}
for i = 1, 24 do B[i] = {x = i, y = 0, z = 0, vx = 0, vy = 0, vz = 0, m = 1, e = 0} end
local function advance(b, n, dt)
  for i = 1, n do
    local o = b[i]
    local x, y, z, vx, vy, vz, m = o.x, o.y, o.z, o.vx, o.vy, o.vz, o.m
    local r = x * x + y * y + z * z + 1
    local f = m * dt
    vx = vx - x * f + y * f
    vy = vy - y * f + z * f
    vz = vz - z * f + x * f
    o.e = o.e + vx * vx + vy * vy + vz * vz - r
    o.vx = vx; o.vy = vy; o.vz = vz
    o.x = x + vx * dt; o.y = y + vy * dt; o.z = z + vz * dt
    if o.e > 1000 or o.e < -1000 then o.e = o.e * 0 end
  end
end
for r = 1, 8 do advance(B, 24, 0) end
for r = 1, 200 do advance(B, 12, 0.001) end
for r = 1, 10000 do advance(B, 24, 0.001) end
print(string.format("%.6f %.6f %.6f", B[1].x, B[7].vy, B[24].z))
