-- evaluation
local M = {}
local function points(n)
  local a = {}
  for i = 1, n do
    a[i] = { x = (i * 47) % 251, y = i * i % 257 }
  end
  return a
end
function M.line_raster()
  local p = points(350)
  local pixels = {}
  for i = 2, #p do
    local x, y = p[i - 1].x, p[i - 1].y
    local u, v = p[i].x, p[i].y
    local dx, dy = math.abs(u - x), -math.abs(v - y)
    local sx, sy = x < u and 1 or -1, y < v and 1 or -1
    local e = dx + dy
    while true do
      pixels[y * 256 + x] = i
      if x == u and y == v then
        break
      end
      local d = 2 * e
      if d >= dy then
        e = e + dy
        x = x + sx
      end
      if d <= dx then
        e = e + dx
        y = y + sy
      end
    end
  end
  local s = 0
  for k, v in pairs(pixels) do
    s = s + k * v
  end
  return s
end
function M.convex_hull()
  local p = points(3000)
  table.sort(p, function(a, b)
    if a.x == b.x then
      return a.y < b.y
    end
    return a.x < b.x
  end)
  local function half(start, stop, step)
    local h = {}
    for i = start, stop, step do
      local c = p[i]
      while #h >= 2 do
        local a, b = h[#h - 1], h[#h]
        if (b.x - a.x) * (c.y - a.y) > (b.y - a.y) * (c.x - a.x) then
          break
        end
        h[#h] = nil
      end
      h[#h + 1] = c
    end
    local area = 0
    for i = 2, #h do
      area = area + h[i - 1].x * h[i].y - h[i - 1].y * h[i].x
    end
    return area
  end
  return half(1, #p, 1) + half(#p, 1, -1)
end
function M.point_in_polygon()
  local poly = points(64)
  local s = 0
  for i, q in ipairs(points(1000)) do
    local inside = false
    local a = poly[#poly]
    for _, b in ipairs(poly) do
      if (a.y > q.y) ~= (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x then
        inside = not inside
      end
      a = b
    end
    if inside then
      s = s + i
    end
  end
  return s
end
function M.mesh_normals()
  local p = points(5000)
  for i, v in ipairs(p) do
    v.z = i % 61
  end
  local s = 0
  for i = 3, #p do
    local a, b, c = p[i - 2], p[i - 1], p[i]
    local u, v, w = b.x - a.x, b.y - a.y, b.z - a.z
    local x, y, z = c.x - a.x, c.y - a.y, c.z - a.z
    local nx, ny, nz = v * z - w * y, w * x - u * z, u * y - v * x
    local len = math.sqrt(nx * nx + ny * ny + nz * nz)
    if len > 0 then
      s = s + nz / len
    end
  end
  return ("%.7f"):format(s)
end
return M
