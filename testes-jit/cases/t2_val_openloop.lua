-- tier 2: a loop over a function that ends with nil and else gives two values, all passed on:
-- it stays in its region (t2_val_openways.lua has the other forms)
-- decide: rejected 0; entries 7; deopts 0;
local function gen (stop, i)
  i = i + 1
  if i > stop then return nil end
  return i, i * 2
end
local function pass (state, ...)
  if state == nil then return nil end
  return state, ...
end
local function sum (n)
  local s, i, x = 0, 0
  repeat
    i, x = pass(gen(n, i))
    s = s + (x or 0)
  until i == nil
  return s
end
local s = 0
for k = 1, 300 do s = s + sum(100) end
print(s)

-- a list of open values, as large as they are many
local function third (i) return nil, nil, i end
local order = {}
for i = 1, 400 do
  local t = {third(i)}
  t.x = 0
  order[i % 8 + 1] = t
end
for i = 1, 8 do print(next(order[i])) end
