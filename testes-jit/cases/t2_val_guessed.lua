-- decide: rejected 0;
-- threshold: 57
-- A function that makes a list and reads it: as its region is compiled nothing is known of the
-- items, so the type of each is a guess.  What indexes or calls a wrong one teaches the next
-- version, and is no reason to refuse the region ('vraises')
local C = {}
C.__index = C
function C:get () return self.x end

local s = 0
local function methods (n)
  local c = {}
  for i = 1, n do c[i] = setmetatable({x = i}, C) end
  for i = 1, #c do s = s + c[i]:get() end
end
local function fields (n)
  local c = {}
  for i = 1, n do c[i] = {x = i} end
  for _, e in ipairs(c) do s = s + e.x end
end
local function closure (n)
  local function add (x) s = s + x end
  for i = 1, n do add(i) end
end
for _, f in ipairs {methods, fields, closure} do
  for i = 1, 3000 do assert(pcall(f, 3)) end
  print(s)
end
-- and the error, when it is one
local function wrong (n, x)
  local c = {}
  for i = 1, n do c[i] = x end
  for _, e in ipairs(c) do s = s + e.x end
end
for i = 1, 3000 do assert(pcall(wrong, 3, C) == (C.x ~= nil)); C.x = 1 end
print(pcall(wrong, 3, 7))
print(pcall(wrong, 3, true))
print(s)
