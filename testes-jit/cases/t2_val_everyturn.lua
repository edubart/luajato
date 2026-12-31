-- A loop that leaves its region in each turn, by a new key of a small table or a metamethod: each
-- entry looks at all items that are left, so that the loop took a time that grew with the square
-- of its length.  After 1000 such turns tier 1 does that instruction.  A table that grows leaves
-- its loop rarely, and teaches nothing
-- decide: entries 2129;
local a, out = {}, {}
for i = 1, 9000 do a[i] = i * 10 end
local F = setmetatable({}, {__index = rawequal})
local function setof (a)
  local n = 0
  for i, x in ipairs(a) do local t = {}; t[x] = i; n = n + t[x]; out = t end
  return n
end
local function get (a)
  local n = 0
  for i = 1, #a do if F[a[i]] == false then n = n + i end end
  return n
end
local function grow (a)
  local t = {}
  for i = 1, #a do t[a[i]] = i end
  return t[a[#a]]
end
for i = 1, 3 do print(setof(a), get(a), grow(a)) end
