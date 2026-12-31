-- decide: compiled 19, rejected 0;
-- a loop gets hot while the 64 MB of code are full: it gets its region when a
-- collection has made room, and so does one that wants a new version then
local function sum (a, n)
  local s = 0
  for i = 1, n do s = s + a[i % 8 + 1] end
  return s
end
local ints, mixed = {1, 2, 3, 4, 5, 6, 7, 8}, {1, 2.5, 3, 4.5, 5, 6.5, 7, 8.5}
local keep = {}
-- 'count' functions of 'items' additions, all compiled.  ('gsub' is the loop: one in
-- Lua would get regions itself, more or fewer by the room that is left)
local function add (items, count)
  local src = "local n, t = ...; local s = 0; " ..
              string.rep("s = s + (t.x or n) ", items) .. "return s"
  string.gsub(string.rep(" ", count), " ", function ()
    keep[#keep + 1] = assert(load(src)); keep[#keep](1, keep)
  end)
end
local function fill ()
  collectgarbage("stop")  -- (else the JIT makes room by itself)
  keep = {}
  add(250, 384)  -- (over 1 MB of code in one function: arm64 and riscv64 have none)
  add(16, 64)  -- (what is left after them)
  add(0, 2000)  -- (the pages with one piece each, and what is left then)
end
local function room ()
  keep = nil; collectgarbage("restart"); collectgarbage()
end
-- (what is compiled now needs no room later: tier 1's code of 'sum', the regions of 'add')
sum(ints, 0)
add(1, 50); add(1, 50); add(1, 50); add(1, 50)
fill()
print(sum(ints, 40000))
room()
print(sum(ints, 100000))
fill()
print(sum(mixed, 40000))
room()
print(sum(mixed, 100000))
