-- A loop that begins or ends one item behind the array of 16 items (t2.val.first, last).  The
-- byte there still is the tag of a float, from an array of 17 at the same place: both take 160
-- bytes, so the size alone tells it
local function first (a, n) local s = 0.0 for i = n, 8, -1 do s = s + (a[i] or 100) end return s end
local function last (a, n) local s = 0.0 for i = n % 2, n, 2 do s = s + (a[i + 1] or 100) end return s end
local function new ()  -- 100 of them
  local ts = {}
  for i = 1, 400 do
    ts[i] = {.5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5}
  end
  ts = {}
  collectgarbage()
  for i = 1, 100 do
    ts[i] = {.5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5, .5}
  end
  return ts
end
for i, f in ipairs{first, last} do
  for r = 1, 4 do
    f = load(string.dump(f))  -- (compiled anew)
    for _, t in ipairs(new()) do f(t, 17 - i) f(t, 17 - i) end
    local s = 0
    for _, t in ipairs(new()) do s = s + f(t, 18 - i) end
    print(i, s)
  end
end
