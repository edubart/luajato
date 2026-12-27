-- tier 2: a call, a return and a constructor take the results of a function that gives more
-- values on one way than on another: each way goes through them by itself
local function gen (stop, i)
  i = i + 1
  if i > stop then return nil end
  return i, i * 2
end
local function none (stop, i)
  if i % 7 == 3 then return end
  if i % 7 == 5 then return i, stop, i + stop end
  return i + 1
end
local function pass (f, state, ...)
  if state == nil then return nil end
  return state, f(...)
end
local function add (a, b, c) return (a or 1) + 2 * (b or 2) + 3 * (c or 3) end
local function sub (a, b) return (a or 5) - (b or 6) end
local function count (...) return select('#', ...) end
local function last (stop, i) return none(stop, i) end   -- (the call in the place of a return)
local function own (stop, i) return i, none(stop, i) end

local function run (n)
  local s, v = 0, 0
  local function use (x) v = v + (x or 0); return x == n end
  local state, r = 0, nil
  repeat state, r = pass(use, gen(n, state)) until state == nil or r
  for i = 1, n do
    local f = i % 3 == 0 and sub or add                 -- (two functions, three lengths)
    s = s + f(none(n, i)) + add(last(n, i)) + sub(own(n, i))
    s = s + count(none(n, i)) + count(i, last(n, i)) * 10
    s = s + select('#', none(n, i)) + #{none(n, i)} + (math.max(0, last(n, i)))
    local ok, x = pcall(add, none(n, i))
    s = s + x
  end
  return s, v, state, r
end
for i = 1, 60 do run(i) end
print(run(100))
print(run(500))

-- what is called cannot be in the region: the other way goes on all the same
local function put (n)
  local s = 0
  for i = 1, n do
    local t = table.pack(none(n, i))
    s = s + t.n + tostring(select(-1, 0, none(n, i))):len()
    s = s + #string.format('%d %s', i, last(n, i) or 0)
  end
  return s
end
for i = 1, 40 do put(i) end
print(put(300))

-- in the region's own return and last call
local function out (n, i) return none(n, i) end
local function tail (n, i) return count(none(n, i)) end
local s = 0
for i = 1, 2000 do s = s + count(out(9, i)) + tail(9, i) * 3 end
print(s)
