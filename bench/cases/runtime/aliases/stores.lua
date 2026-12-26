-- train
-- Identical-looking table references can designate the same storage or
-- independent storage. Results depend on observing writes in source order.
local M = {}
local n = 16384

function M.overlapping_stores()
  local a, b = { x = 0 }, { x = 0 }
  local function pair(t, u, i)
    t.x = i
    u.x = -i
    return t.x - u.x
  end
  local sum = 0
  for i = 1, n do
    sum = sum + pair(a, i % 8 == 0 and a or b, i)
  end
  local m = n / 8
  assert(sum == n * (n + 1) - 8 * m * (m + 1))
  return sum
end

function M.index_before_write()
  local t = { 1, 2, 3, 4, 5, 6, 7, 8 }
  local k = 1
  for i = 1, n do
    -- The indexed destination is determined before the local is updated.
    k, t[k] = k % 8 + 1, i
  end
  local v = 0
  for i = 1, 8 do
    assert(t[i] == n - 8 + i)
    v = v + i * t[i]
  end
  return v
end

function M.rotate_references()
  local a, b, c = { value = 1 }, { value = 2 }, { value = 3 }
  local original = a
  local sum = 0
  for i = 1, n do
    a, b, c = b, c, a
    c.value = c.value + i
    if i % 257 == 0 then
      sum = sum + original.value
    end
  end
  assert(a.value + b.value + c.value == 6 + n * (n + 1) / 2)
  assert(original == c)
  return sum
end

function M.store_from_callback()
  local current = { v = 3 }
  local function adjust(obj, i)
    if i % 37 == 0 then
      obj.v = obj.v + 5
    end
  end
  local delta = 0
  for i = 1, n do
    local old = current.v
    adjust(current, i)
    delta = delta + i * (current.v - old)
  end
  local count = math.floor(n / 37)
  assert(current.v == 3 + 5 * count and delta == 185 * count * (count + 1) / 2)
  return delta
end

function M.shared_upvalue_slot()
  local function make(v)
    local function add(i)
      v = v + i
    end
    local function read()
      return v
    end
    return add, read
  end
  local addA, getA = make(0)
  local addB, getB = make(0)
  local update = addA
  local s = 0
  for i = 1, n do
    if i % 256 == 1 then
      update = addA
    elseif i % 256 == 129 then
      update = addB
    end
    update(i)
    s = s + getA() - getB()
  end
  assert(getA() + getB() == n * (n + 1) / 2 and getB() - getA() == 64 * n)
  return s
end

function M.rebound_root()
  local function replace(state, i)
    if i % 64 == 0 then
      state.node = { value = -i }
    end
  end
  local state = { node = { value = 0 } }
  local sum = 0
  for i = 1, n do
    local prev = state.node
    replace(state, i)
    prev.value = i
    sum = sum + state.node.value
  end
  assert(state.node.value == -n)
  local count = n / 64
  assert(sum == n * (n + 1) / 2 - 64 * count * (count + 1))
  return sum
end

function M.transient_record()
  -- Only rare calls publish the otherwise short-lived pair to another frame.
  local saved = {}
  local function project(x, y, escape)
    local p = { x = x + y, y = x - y }
    if escape then
      saved[#saved + 1] = p
    end
    return p.x + p.y
  end
  local s = 0
  for i = 1, n do
    s = s + project(i, i % 23, i % 127 == 0)
  end
  assert(s == n * (n + 1))
  for i, p in ipairs(saved) do
    local x = i * 127
    assert(p.x == x + x % 23 and p.y == x - x % 23)
    s = s + p.y
  end
  assert(#saved == math.floor(n / 127))
  return s
end

function M.index_overlap()
  local t = { 0, 0, 0, 0, 0, 0, 0, 0 }
  local s = 0
  for i = 1, n do
    local j = i % 8 + 1
    local k = (i * 3) % 8 + 1
    t[j] = i
    t[k] = i * 2
    s = s + t[j]
  end
  local same = n / 4
  assert(s == n * (n + 1) / 2 + 2 * same * (same + 1))
  return s
end

function M.indirect_cycle()
  local a, b = { count = 0 }, { count = 0 }
  a.next, b.next = b, a
  local p = a
  local total = 0
  for i = 1, n do
    p.next.next.count = p.count + 1
    total = total + p.count
    p = p.next
  end
  assert(a.count == n / 2 and b.count == n / 2 and p == a)
  return total
end
return M
