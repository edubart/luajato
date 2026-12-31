-- the region has these '__tostring' in it
-- decide: rejected 0; entries 12; deopts 0;
local P = {__tostring = function (o) return o.name end}
local Q = {__tostring = function (o) return "x" .. o.x end}
local p, q = setmetatable({name = "abc"}, P), setmetatable({x = 1}, Q)
local function text (o) return tostring(o) end
local n = 0
for i = 1, 5000 do
  q.x = i
  n = n + #tostring(p) + #tostring(q) + #text(p)
end
print(n)
