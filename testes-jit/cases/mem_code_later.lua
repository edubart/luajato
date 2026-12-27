-- decide: compiled 15, rejected 0;
-- a loop gets hot while the 64 MB of code are full: it gets its region when a
-- collection has made room, and so does one that wants a new version then
local function sum (a, n)
  local s = 0
  for i = 1, n do s = s + a[i % 8 + 1] end
  return s
end
local ints, mixed = {1, 2, 3, 4, 5, 6, 7, 8}, {1, 2.5, 3, 4.5, 5, 6.5, 7, 8.5}
local function fill ()
  local keep, t, s = {}, {}, 0
  for k = 1, 4000 do t[k] = "s = s + (t.x" .. k % 200 .. " or n)" end
  local src = "local n, t = ...; local s = 0; " .. table.concat(t, " ") .. " return s"
  for i = 1, 24 do
    keep[i] = assert(load(src)); s = s + keep[i](i, {x3 = i})
  end
  for i = 1, 1100 do  -- (the pages with one piece each)
    keep[#keep + 1] = assert(load("return ...")); s = s + keep[#keep](i)
  end
  return s, sum(ints, 40000)
end
print(fill())
collectgarbage()
print(sum(ints, 100000))
collectgarbage("stop")  -- (then the JIT makes no room by itself, either)
print(fill())
collectgarbage("restart")
print(sum(mixed, 40000))
collectgarbage()
print(sum(mixed, 100000))
