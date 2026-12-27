-- decide: compiled 38, rejected 0;
-- the 64 MB of code get full of functions that nobody uses any more, while the
-- collector, which does not know of the code, sees no reason to run: a collection makes
-- room, and what comes then is compiled
local live = {}
for i = 1, 60000 do live[i] = {i} end
collectgarbage(); collectgarbage()
local t, s = {}, 0
for k = 1, 4000 do t[k] = "s = s + (t.x" .. k % 200 .. " or n)" end
local src = "local n, t = ...; local s = 0; " .. table.concat(t, " ") .. " return s"
for i = 1, 14 do s = s + assert(load(src))(i, {x3 = i}) end
for i = 1, 1100 do s = s + assert(load("return ..."))(i) end
for i = 1, 20 do
  s = s + assert(load("local n = ...; local s = 0; for i = 1, 100 do s = s + i % n end return s"))(i)
end
print(s, #live)
