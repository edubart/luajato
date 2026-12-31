-- a function that a region inlined is dropped and collected while a call of the region runs;
-- then the region leaves with a table of its own unmade.  What this exit holds of the region's
-- functions must not be the one that is freed (only the asan build shows that for certain)
local t, list, drop, last, kept = {x = 1}, {}, {}, {}, nil
local source = "return function (x) return x + 1 end"
t.f = load(source)()
for i = 1, 200 do list[i] = i end
function last.f (o) kept = o end

-- (too long to be inlined)
local work = load("local drop = ... return function (i) if drop[i] then drop[i]() end " ..
                  "if DEAD then " .. ("D = D + 1 "):rep(300) .. "end return i end")(drop)

local function loop (n, at)
  local s = 0
  for i = 1, n do
    s = s + t.f(i)
    s = s + work(i)
    local o = {a = i, b = i + 0.5}
    o[1] = i
    s = s + o.a
    if i == at then t.x = nil end
    s = s + list[i]
    s = s + o.b
    if i == at then last.f(o) end
    o = nil
  end
  return s
end

for i = 1, 30 do loop(200, -1) end
list[50] = "50"
drop[50] = function ()
  t.f = load(source)()
  collectgarbage(); collectgarbage()
end
for k = 1, 3 do
  print(loop(60, 50), kept[1], kept.a, kept.b)
  for i = 1, 20 do
    collectgarbage()
    local x = {}
    for j = 1, 100 do x[j] = {j} end
  end
end
