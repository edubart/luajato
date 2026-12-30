-- regions do all of these calls of 'select' themselves, also after a return and with open results
-- decide: rejected 0; entries 7; deopts 0;
local function count (...) return select("#", ...) end
local function rest (...) return select(2, ...) end
local function last (...) return (select(-1, ...)) end
local function two (...) local a, b = select(2, ...); return a, b end
local s = 0
for i = 1, 3000 do
  local a, b = rest(1, i, 2)
  local c, d = two(i, i + 1, i + 2)
  s = s + a * b + c - d + count(i, rest(i, i)) + last(i, i, 3) + select("#", rest(i, i, i))
end
print(s)
