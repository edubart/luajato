-- a queue of events in a heap, whose events may add others; its loops follow a store or
-- begin in a function that a loop calls
local function run (n, max)
  local q, c, log = {}, 0, 0
  local function less (a, b) c = c + 1 return a[1] < b[1] or a[1] == b[1] and a.id < b.id end
  local function push (t, f)
    c = c + 1
    local e = {t, id = #q + c, f = f}
    local i = #q + 1
    q[i] = e
    while i > 1 do
      local p = i // 2
      if less(q[i], q[p]) then q[i], q[p] = q[p], q[i]; i = p else break end
    end
  end
  local function pop ()
    local r, m = q[1], #q
    q[1] = q[m]; q[m] = nil; m = m - 1
    local i = 1
    while true do
      local l, s = i * 2, i
      if l <= m and less(q[l], q[s]) then s = l end
      if l + 1 <= m and less(q[l + 1], q[s]) then s = l + 1 end
      if s == i then return r end
      q[i], q[s] = q[s], q[i]; i = s
    end
  end
  for i = 1, n do
    push((i * 5) % 11 + 0.5, function (t)
      log = log + i
      if i < 5 and #q < 20 and c < max then push(t + 2, function () log = log * 3 + 1 end) end
    end)
  end
  while #q > 0 do local e = pop(); e.f(e[1]); log = log % 100003 end
  return log .. " " .. c
end
for r = 1, 5 do
  for n = 1, 24 do io.write(run(n % 12 + 1, 500), n % 12 == 0 and "\n" or ", ") end
end
