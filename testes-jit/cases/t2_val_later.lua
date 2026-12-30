-- A function whose loops have regions gets its own from the middle of the last one, where
-- the slots have their values ('waitforloop'), not as it begins.
-- threshold: 100
-- decide: compiled 11, rejected 0

-- the tables are made in the function: nothing is known of them as it begins.  (C calls it,
-- so that no loop inlines it)
local s, n = 0, 0
local function rows ()
  local a, b = {}, {}
  for i = 1, 40 do a[i] = i * 3 end
  for k = 1, 3 do
    for i = 1, 40 do b[i] = a[i] + k end
    a, b = b, a
  end
  n = n % 30 + 1
  s = s + a[n] + b[40 - n]
end
string.gsub(("x"):rep(1500), "x", rows)
print(s)

-- the loop has a region, and never runs again: the function gets one all the same
n = 30
local function sum ()
  local t = 0
  for i = 1, n do t = t + i end
  s = s + t + 1
end
for i = 1, 1200 do
  if i == 50 then n = 0 end
  string.gsub("x", "x", sum)
end
print(s)
