-- A number that is an integer in some calls and a float in others has two parts, its value as a
-- float and its tag.  One part is not the whole number, nor is it with the tag of another way

-- the variable of a float loop is a float, also where it begins at an integer
local function first(t, k, lim, z)
  local x = t[k]
  if x then
    local s = 0
    for i = x, lim, 0.5 do
      s = s + 0.5
      if s > z then x = i; break end
    end
  end
  return x
end

local function at(x, lim)
  for i = x, lim, 0.5 do x = i; break end
  return x
end

-- the same in a function that is too large to be inlined, by a branch that never runs
local dead = {}
for i = 1, 260 do dead[i] = "D = D .. " .. i .. " D = {D}" end
local alone = load("return function(x, lim, z)\nif DEAD then " .. table.concat(dead, "\n") .. [[

end
local s = 0
for i = x, lim, 0.5 do
  s = s + 0.5
  if s > z then x = i; return x end
end
return x end]])()

-- the same number, by a field that was nil: its tag has two names after the inner 'if'
local function ways(x, t, n, o)
  local y
  for i = 1, n do
    local c = i % 4
    if c > 1 then
      if c > 2 then t.f = x; y = t.f; t.f = nil else y = x end
      t.g = y
    else
      y = x
    end
    o[i] = y
  end
end

local list, out = {1, 2.5, 3, 4.5, false, 7}, {}
for r = 1, 12000 do
  local a, b = first(list, r % 6 + 1, r % 5 == 0 and 0 or 100, 0), at(list[r % 4 + 1], 100)
  local c = alone(r % 3 == 0 and r or r + 0.5, 1e9, r % 2 * 1.5)
  if r % 3000 < 12 then out[#out + 1] = tostring(a) .. "/" .. tostring(b) .. "/" .. tostring(c) end
end
print(table.concat(out, " "))

local t, o = {f = 0.5, g = 0.5}, {}
out = {}
for r = 1, 3000 do
  local x = (r % 3 == 0 and r > 1000) and r or r + 0.5
  t.f = nil; t.g = 0.5
  ways(x, t, 40, o)
  if r % 200 < 6 then for i = 1, 8 do out[#out + 1] = tostring(o[i]) end end
end
print(table.concat(out, " "))
