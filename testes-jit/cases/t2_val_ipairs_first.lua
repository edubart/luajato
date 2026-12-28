-- a loop over 'ipairs' whose first turn is compiled apart ('y' starts from an integer) and
-- changes an item that was counted as an integer before: the turns after it look again
local function f (t, q, m)
  local s = 0
  for n = 1, m do
    local y, r = 0, q[n]
    for _, e in ipairs(t) do
      r[n] = 2.5; y = y + 0.5  -- (seen to append to 'r')
      s = s + e
    end
    s = s + y
  end
  return s
end

local function items ()
  local t = {}
  for i = 1, 30 do t[i] = i end
  return t
end

-- 40 times the same table, which gets an item in each turn of the loop outside;
-- but the k-th is 't', the one that the loop inside goes through
local function lists (k, t)
  local q, r = {}, {}
  for i = 1, 40 do q[i] = r end
  if k then
    q[k] = t
    for i = 1, k do r[i] = 1.5 end
  end
  return q
end

for _ = 1, 30 do f(items(), lists(), 29) end
for m = 3, 28 do
  local t = items()
  print(f(t, lists(m, t), m))
end
