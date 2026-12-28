-- One table that 257 variables and fields hold where two ways meet: a count that begins at
-- 0 again after 255 takes it for one that nobody else has (t2.obj.held)
local function list (n, name, sep)
  local s = {}
  for i = 1, n do s[i] = name:gsub("#", i) end
  return table.concat(s, sep)
end
local fields = "    {" .. list(8, "f# = a", ", ") .. "}"
local src = [[
local function g (a, c)
  local @1 = @2
  local p = a
  if c then p = {v = 1} end
  p.v = p.v + 5
  return a.v + p.v
end
return function (c)
  local a = {v = 100}
  local @3 = @4
  local @5 = @6, {f1 = a, f2 = a, f3 = a, f4 = a}
  local s = g(a, c)
  return s
end]]
for n = 63, 71 do  -- (n = 67: 257)
  local f = load((src:gsub("@(%d)", {["1"] = list(n, "g#", ", "), ["2"] = list(n, "a", ", "),
    ["3"] = list(95, "l#", ", "), ["4"] = list(95, "a", ", "),
    ["5"] = list(12, "o#", ", "), ["6"] = list(11, fields, ", ")})))()
  local s = 0
  for i = 1, 2000 do s = s + f(i % 2 == 0) end
  print(n, s)
end
