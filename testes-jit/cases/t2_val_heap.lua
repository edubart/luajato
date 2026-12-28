-- A heap: a function that has just begun compares two items that it does not know yet, since the
-- slots of its variables hold what earlier calls left there
local function heap (n)
  local q, c = {}, 0
  local function less (a, b)
    c = c + 1
    return a[1] < b[1] or a[1] == b[1] and a.id < b.id
  end
  local function push (t)
    local i = #q + 1
    q[i] = {t, id = i + c}
    while i > 1 do
      local p = i // 2
      if not less(q[i], q[p]) then break end
      q[i], q[p] = q[p], q[i]
      i = p
    end
  end
  local function pop ()
    local r, m = q[1], #q - 1
    q[1] = q[m + 1]; q[m + 1] = nil
    local i = 1
    while true do
      local l, s = i * 2, i
      if l <= m and less(q[l], q[s]) then s = l end
      if l + 1 <= m and less(q[l + 1], q[s]) then s = l + 1 end
      if s == i then return r end
      q[i], q[s] = q[s], q[i]
      i = s
    end
  end
  local s = 0
  for i = 1, n do push((i * 5) % 11 + 0.5) end
  while #q > 0 do s = (s * 3 + pop()[1]) % 1000003 end
  return s, c
end
for r = 1, 200 do heap(r % 12 + 1) end
print(heap(5))
print(heap(12))
