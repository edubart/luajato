-- A region that would run instructions of a loop as in tier 1, which the loop's own region
-- does not, is not kept ('vworse').
-- threshold: 100
-- decide: compiled 17, rejected 1; entries 2180; deopts 381;

-- what the field has was made by the function: it is not known which function it is
local function calls (n)
  local a = {f = function (x) return x + 1 end}
  local f = function (x) return x - 1 end
  local s = 0
  for i = 1, 200 do
    if i % 50 == n then a.f, f = f, a.f end
    s = s + a.f(i)
  end
  return s
end
for i = 1, 300 do
  local r = calls(i % 7)
  if i % 100 == 0 then print(r) end
end

-- the same for a later version: the one before stays
local function copies (n)
  local src, dst = {}, {}
  for j = 1, 47 do src[j] = 3 * j end
  local function copy (row, into, delta)
    for i = 1, #row do into[i] = row[i] + delta end
  end
  kept = copy  -- (else it is not made)
  local s = 0
  for i = 1, 150 do
    copy(src, dst, i)
    src, dst = dst, src
    s = s + src[i % 47 + 1]
  end
  return s + n
end
for i = 1, 400 do
  local r = copies(i)
  if i % 100 == 0 then print(r) end
end
