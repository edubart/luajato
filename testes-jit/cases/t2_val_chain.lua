-- tier 2: a table that the region has just made is read by the layout that it has, also when
-- checks of the tables it inherits from failed twice: by name, its loop would do that in each turn
-- decide: compiled 23, rejected 0; entries 628; deopts 112;
local function m (self, a) return a + self.x end
local function chain (p, n, reads)
  for i = 1, n do p = setmetatable({}, {__index = p}) end
  local s = 0
  for i = 1, reads do s = s + p:m(i) - p.y end
  return s
end
local function other (p, n, reads)
  for i = 1, n do local c = {}; c.__index = c; p = setmetatable(c, {__index = p}) end
  local s = 0
  for i = 1, reads do p.n = (p.n or 0) + p.y; s = s + p.n end
  return s
end
local function new (x) return {x = x, y = 1, m = m} end
local t = 0
for i = 1, 100 do t = t + other(new(2.5), i % 9, 9) end
for i = 1, 400 do t = t + chain(new(5), 6, 40) end
print(t, chain(new(1.5), 3, 9), pcall(chain, new("a"), 6, 9))
