-- train
-- Compact Lua task analogues. Work sizes and checks belong to this suite.
local M = {}

-- Dhrystone themes: record assignments through pointers, short strings,
-- enum branches, procedure calls and coupled one- and two-dimensional arrays.
local function update(rec, next_rec, flag)
  next_rec.kind, next_rec.name, next_rec.index = rec.kind, rec.name, rec.index
  if flag then
    next_rec.kind = rec.kind % 3 + 1
    next_rec.index = rec.index + 3
  elseif rec.kind == 1 then
    next_rec.index = rec.index + 1
  elseif rec.kind == 2 then
    next_rec.index = rec.index - 1
  else
    next_rec.index = rec.index + 2
  end
  return next_rec.index % 32 + 1
end
function M.dhrystone_records()
  local p, q = { kind = 1, index = 0, name = "one" }, {}
  p.link, q.link = q, p
  local a, grid = {}, {}
  for i = 1, 32 do
    a[i], grid[i] = 0, {}
    for j = 1, 32 do
      grid[i][j] = 0
    end
  end
  local names = { "alpha", "beta", "delta", "gamma", "theta", "zeta" }
  for i = 1, 8000 do
    local name = names[i % 6 + 1]
    local k = update(p, p.link, p.name < name)
    p = p.link
    p.name = name
    a[k] = a[k] + 1
    local j = p.kind + i % 29
    grid[k][j] = grid[k][j] + p.index
  end
  local count, s = 0, 0
  for i = 1, 32 do
    count = count + a[i]
    for j = 1, 32 do
      s = s + grid[i][j] * (i + j)
    end
  end
  assert(count == 8000 and p.link.link == p)
  return s
end

-- Whetstone themes: array elements passed by reference, trigonometric and
-- transcendental functions, arithmetic recurrences and indirect addressing.
local function mix(a, f)
  local x, y, z, w = a[1], a[2], a[3], a[4]
  a[1] = (x + y + z - w) * f
  a[2] = (x + y - z + w) * f
  a[3] = (x - y + z + w) * f
  a[4] = (-x + y + z + w) * f
end
function M.whetstone_math()
  local a = { 1.0, -2.0, 3.0, -4.0 }
  local s = 0
  for i = 1, 5000 do
    mix(a, 0.499995)
    local j = i % 4 + 1
    local t = math.sin(a[j]) * math.cos(a[5 - j])
    s = s + math.sqrt(math.exp(math.log(2 + t) * 0.75))
  end
  local squared = 0
  for i = 1, 4 do
    squared = squared + a[i] * a[i]
  end
  assert(math.abs(squared - 30 * 0.99999 ^ 10000) < 1e-8)
  return ("%.6f"):format(s)
end

-- CoreMark-style recognition of signed decimal tokens with optional exponent.
local states = {
  { 2, 3, 4 },
  { nil, 3, 4 },
  { nil, 3, 5, 6 },
  { nil, 5 },
  { nil, 5, nil, 6 },
  { 7, 8 },
  { nil, 8 },
  { nil, 8 },
}
local function recognize(s)
  local state = 1
  for i = 1, #s do
    local c = s:byte(i)
    local kind = (c == 43 or c == 45) and 1
      or (c >= 48 and c <= 57) and 2
      or c == 46 and 3
      or (c == 101 or c == 69) and 4
    state = states[state][kind]
    if not state then
      return 0
    end
  end
  if state == 3 or state == 5 or state == 8 then
    return state
  end
  return 0
end
local samples =
  { "-3.7E-12", "+100", "+.", ".e", "3.", "ee", "0", "23x7", "7e-8", ".2e+7", "1.5", "..5", "22e" }
function M.number_state_machine()
  local valid, s = 0, 0
  for i = 1, 5200 do
    local token = samples[(i * 17) % #samples + 1]
    local kind = recognize(token)
    if kind > 0 then
      valid = valid + 1
    end
    s = s + kind * i
  end
  assert(valid == 2800)
  return s
end

local function sort_list(head)
  if not head.next then
    return head
  end
  local mid, last = head, head.next
  while last and last.next do
    mid, last = mid.next, last.next.next
  end
  local tail = mid.next
  mid.next = nil
  local a, b = sort_list(head), sort_list(tail)
  local dummy = {}
  local cursor = dummy
  while a and b do
    if a.key <= b.key then
      cursor.next, a = a, a.next
    else
      cursor.next, b = b, b.next
    end
    cursor = cursor.next
  end
  cursor.next = a or b
  return dummy.next
end
function M.linked_merge()
  local head
  for i = 1500, 1, -1 do
    head = { key = (i * i + 7 * i) % 107, seq = i, next = head }
  end
  head = sort_list(head)
  local count, s = 0, 0
  while head do
    local tail = head.next
    if tail then
      assert(head.key < tail.key or (head.key == tail.key and head.seq < tail.seq))
    end
    count = count + 1
    s = s + count * head.seq
    head = tail
  end
  assert(count == 1500)
  return s
end

return M
