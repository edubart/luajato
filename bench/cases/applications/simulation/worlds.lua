-- train
local M = {}

-- Dense component arrays with stable external handles. Removing an expired
-- projectile moves the last live entity into the newly vacated slot.
function M.entity_systems()
  local dense, slot, x, y, vx, vy, expires = {}, {}, {}, {}, {}, {}, {}
  local issued, removed, reflections = 0, 0, 0
  local function spawn(t)
    issued = issued + 1
    local id = issued
    local i = #dense + 1
    slot[id], dense[i] = i, id
    x[i], y[i] = id * 23 % 512, id * 37 % 512
    vx[i], vy[i] = id % 9 - 4, id % 11 - 5
    expires[i] = t + id % 18 + 4
  end
  local function erase(i)
    local tail = #dense
    local id = dense[i]
    if i ~= tail then
      local moved = dense[tail]
      dense[i], slot[moved] = moved, i
      x[i], y[i], vx[i], vy[i], expires[i] = x[tail], y[tail], vx[tail], vy[tail], expires[tail]
    end
    slot[id], dense[tail] = nil, nil
    removed = removed + 1
  end
  for t = 1, 120 do
    for i = 1, 14 do
      spawn(t)
    end
    for i = #dense, 1, -1 do
      if expires[i] <= t then
        erase(i)
      end
    end
    for i = 1, #dense do
      x[i], y[i] = x[i] + vx[i], y[i] + vy[i]
      if x[i] < 0 or x[i] >= 512 then
        vx[i] = -vx[i]
        x[i] = x[i] + 2 * vx[i]
        reflections = reflections + 1
      end
      if y[i] < 0 or y[i] >= 512 then
        vy[i] = -vy[i]
        y[i] = y[i] + 2 * vy[i]
        reflections = reflections + 1
      end
    end
    assert(#dense == issued - removed)
  end
  local sum = 0
  for i, id in ipairs(dense) do
    assert(slot[id] == i and expires[i] > 120)
    assert(x[i] >= 0 and y[i] >= 0 and x[i] < 512 and y[i] < 512)
    sum = sum + id * (x[i] + y[i] * 512)
  end
  return sum + reflections
end

-- Single-track sections serve trains in both directions. A min-heap orders
-- requests by time, breaking ties by train number. Reservations never overlap.
function M.rail_dispatch()
  local heap, free, log = {}, {}, {}
  for i = 1, 12 do
    free[i] = 0
    log[i] = {}
  end
  local function before(a, b)
    return a.ready < b.ready or (a.ready == b.ready and a.id < b.id)
  end
  local function push(train)
    local i = #heap + 1
    while i > 1 do
      local p = math.floor(i / 2)
      if before(heap[p], train) then
        break
      end
      heap[i] = heap[p]
      i = p
    end
    heap[i] = train
  end
  local function pop()
    local first = heap[1]
    local tail = table.remove(heap)
    if #heap == 0 then
      return first
    end
    local i = 1
    while i * 2 <= #heap do
      local k = i * 2
      if k < #heap and before(heap[k + 1], heap[k]) then
        k = k + 1
      end
      if before(tail, heap[k]) then
        break
      end
      heap[i] = heap[k]
      i = k
    end
    heap[i] = tail
    return first
  end
  for i = 1, 180 do
    local dir = i % 2 == 0 and 1 or -1
    push({ id = i, ready = math.floor(i / 2) * 3, dir = dir, next = dir == 1 and 1 or 12 })
  end
  local sum, last = 0, 0
  while #heap > 0 do
    local train = pop()
    assert(train.ready >= last)
    last = train.ready
    local k = train.next
    local enter = math.max(train.ready, free[k])
    free[k] = enter + 4 + (train.id + k) % 5
    log[k][#log[k] + 1] = { enter, free[k] }
    sum = sum + train.id * (enter - train.ready)
    train.ready = free[k] + 1
    train.next = k + train.dir
    if free[train.next] then
      push(train)
    end
  end
  for _, reservations in ipairs(log) do
    assert(#reservations == 180)
    for i = 2, #reservations do
      assert(reservations[i - 1][2] <= reservations[i][1])
    end
  end
  return sum
end

-- Each belt proposes transfers from a snapshot. Resolve downstream contention
-- before committing the moves so no parcel can advance twice in one tick.
function M.conveyor_merge()
  local cells, destination = {}, {}
  for i = 1, 640 do
    destination[i] = i % 640 + 1
    if i % 40 == 0 and i < 600 then
      destination[i] = i + 41
    end
    if i % 7 < 3 then
      cells[i] = i
    end
  end
  local function inventory()
    local n, total, seen = 0, 0, {}
    for _, id in pairs(cells) do
      assert(not seen[id])
      seen[id] = true
      n, total = n + 1, total + id
    end
    return n, total
  end
  local count, total = inventory()
  local jams, moves = 0, 0
  for t = 1, 100 do
    local source = {}
    for i = 1, 640 do
      local j = destination[i]
      if cells[i] and not cells[j] then
        if source[j] then
          jams = jams + 1
          if t % 2 == 0 then
            source[j] = i
          end
        else
          source[j] = i
        end
      end
    end
    for j, i in pairs(source) do
      assert(cells[i] and not cells[j])
      cells[j], cells[i] = cells[i], nil
      moves = moves + 1
    end
  end
  local n, check = inventory()
  assert(n == count and check == total and jams > 0)
  local sum = 0
  for k, id in pairs(cells) do
    sum = sum + k * id
  end
  return sum + jams + 17 * moves
end

-- Spatial bins generate pairs for axis-aligned rigid bodies. Resolve contacts
-- at equal mass with a normal velocity exchange. Assert energy conservation.
function M.binned_contacts()
  local bodies = {}
  local function energy()
    local e = 0
    for _, b in ipairs(bodies) do
      e = e + b.dx * b.dx + b.dy * b.dy
    end
    return e
  end
  for i = 1, 128 do
    bodies[i] = { x = i * 17 % 510 + 1, y = (i * i * 7) % 510 + 1, dx = i % 9 - 4, dy = i % 7 - 3 }
  end
  local initial, collisions = energy(), 0
  local function integrate(p, v)
    p = p + v
    if p < 0 then
      return -p, -v
    end
    if p > 511 then
      return 1022 - p, -v
    end
    return p, v
  end
  for frame = 1, 36 do
    local bins = {}
    for id, a in ipairs(bodies) do
      a.x, a.dx = integrate(a.x, a.dx)
      a.y, a.dy = integrate(a.y, a.dy)
      local key = math.floor(a.x / 16) + 34 * math.floor(a.y / 16)
      for row = -34, 34, 34 do
        for k = key + row - 1, key + row + 1 do
          local cell = bins[k]
          if cell then
            for _, j in ipairs(cell) do
              local b = bodies[j]
              local x, y = a.x - b.x, a.y - b.y
              if math.abs(x) < 16 and math.abs(y) < 16 then
                if math.abs(x) > math.abs(y) then
                  if x * (a.dx - b.dx) < 0 then
                    a.dx, b.dx = b.dx, a.dx
                    collisions = collisions + 1
                  end
                elseif y * (a.dy - b.dy) < 0 then
                  a.dy, b.dy = b.dy, a.dy
                  collisions = collisions + 1
                end
              end
            end
          end
        end
      end
      if not bins[key] then
        bins[key] = {}
      end
      local cell = bins[key]
      cell[#cell + 1] = id
    end
  end
  assert(energy() == initial and collisions > 0)
  local sum = 0
  for i, b in ipairs(bodies) do
    sum = sum + i * (b.x + 512 * b.y)
  end
  return sum + collisions
end

-- A tick-based event loop resumes actors only when a timer expires or a reply
-- arrives. Multiple outstanding timers with the same due tick preserve order.
function M.actor_mailboxes()
  local timers, actors, seen = {}, {}, {}
  local function after(t, to, from, value)
    if not timers[t] then
      timers[t] = {}
    end
    local queue = timers[t]
    queue[#queue + 1] = { to, from, value }
  end
  local total, replies = 0, 0
  for id = 1, 48 do
    actors[id] = coroutine.create(function(now, from, value)
      while true do
        if from == 0 then
          local peer = (id * 5 + value) % 48 + 1
          after(now + 1 + value % 4, peer, id, value)
        elseif value > 0 then
          after(now + 1 + id % 5, from, id, -value)
        else
          local job = -value
          assert(not seen[job] and job % 48 + 1 == id)
          seen[job] = true
          total, replies = total + job * now, replies + 1
        end
        now, from, value = coroutine.yield()
      end
    end)
  end
  for job = 1, 2600 do
    after(job % 61, job % 48 + 1, 0, job)
  end
  for now = 0, 69 do
    if timers[now] then
      for _, message in ipairs(timers[now]) do
        local ok, err = coroutine.resume(actors[message[1]], now, message[2], message[3])
        assert(ok, err)
      end
      timers[now] = nil
    end
  end
  assert(replies == 2600 and next(timers) == nil)
  return total
end
return M
