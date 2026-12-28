-- A function whose loops have regions gets its own from the middle of the last one, where
-- the slots have their values ('waitforloop'), not as it begins.
-- threshold: 100
-- decide: compiled 14, rejected 0

-- the tables are made in the function: nothing is known of them as it begins
local function rows (n)
  local a, b = {}, {}
  for i = 1, 40 do a[i] = i * 3 end
  for k = 1, 3 do
    for i = 1, 40 do b[i] = a[i] + k end
    a, b = b, a
  end
  return a[n] + b[40 - n]
end
local s = 0
for i = 1, 400 do s = s + rows(i % 30 + 1) end
print(s)

-- the loop has a region, and never runs again: the function gets one all the same.  (C calls
-- it, so that no loop inlines it)
local n = 30
local function sum ()
  local t = 0
  for i = 1, n do t = t + i end
  s = s + t + 1
end
for i = 1, 600 do
  if i == 50 then n = 0 end
  string.gsub("x", "x", sum)
end
print(s)
