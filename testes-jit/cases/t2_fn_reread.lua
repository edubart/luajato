-- a closure made in an inlined function reads an upvalue through that function, which was read
-- again from its slot, since tier 1 made the long list before it: one level, two levels, and in
-- a last call, where the closure takes the place of the function
local function size()
  local t = {10, 0, 16, 1, 1, 13, 10, 13, 16}
  local fn = function() return tonumber(1) end
  local n = 0
  while fn() do n = n + 1; if n > 50 then break end end
  return n + #t
end

local function deep(o)
  local t = {10, 0, 16, 1, 1, 13, 10, 13, 16}
  local fn = function(k)
    local g = function() return tonumber(k) end
    return g() + g()
  end
  local n = 0
  while fn(n) < 100 do n = n + 1 end
  return n + #t
end

local function last(o)
  local t = {10, 0, 16, 1, 1, 13, 10, 13, 16}
  local fn = function() return tonumber(1) end
  return fn()
end

local C = {size = size, deep = deep, last = last}; C.__index = C
local function f(o) return o:size() or 1 end
local function h(o) return o:deep() or 1 end
local function l(o) return o:last() or 1 end
for i = 1, 5 do f(setmetatable({}, C)); h(setmetatable({}, C)); l(setmetatable({}, C)) end
print(f(setmetatable({}, C)), h(setmetatable({}, C)), l(setmetatable({}, C)))
