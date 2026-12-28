-- loops whose iterator is no 'next' or that of 'ipairs', or gets other values than from
-- 'pairs' and 'ipairs', also where a region begins inside the loop; limits of counted
-- loops that are floats far away; items carried from turn to turn beside others
local iter = ipairs{}

local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(...) end
  print(name, r)
end

-- the same loop with several iterators
local function walk (max)
  return function (f, t, c)
    local n, s = 0, ""
    for k, v in f, t, c do
      n = n + 1
      if n > max then break end
      if n < 9 then s = s .. tostring(k) .. "=" .. tostring(v) .. " " end
    end
    return n .. " " .. s
  end
end
local holes = {10, nil, 30, x = 1}
local chain = {2, 3, 4, 5, a = "b", b = "c"}
for _, w in ipairs{walk(5), walk(20)} do
  run("next", w, next, {1, 2, 3})
  run("next, holes", w, next, holes)
  run("next from 1", w, next, holes, 1)
  run("rawget", w, rawget, chain, 1)
  run("rawget, names", w, rawget, chain, "a")
  run("unpack", w, table.unpack, {7, 8})
  run("iter", w, iter, {1, 2, 3}, 0)
  run("iter from 2", w, iter, {1, 2, 3}, 2)
  run("iter, float", w, iter, {1, 2, 3}, 0.0)
  run("iter, string", w, iter, {1, 2, 3}, "1")
  run("iter of a string", w, iter, "abc", 0)
  run("iter, holes", w, iter, holes, 0)
end
-- for each iterator a new function, whose first loop is long
do
  local long = {}
  for i = 1, 3000 do long[i] = i + 1 end
  local function inside (g, t, c)
    local s, n = 0, 0
    for k, v in g, t, c do s = s + k; n = n + 1 end
    return s .. " " .. n
  end
  print("iter", inside(iter, long, 0))
  print("rawget", inside(rawget, long, 1))
  print("iter", inside(iter, long, 2.0))
  long[1500] = nil
  print("next", inside(next, long, 1), inside(iter, long, 5), inside(rawget, long, 7))
  local function first (g, t, c)
    local s, n = 0, 0
    for k in g, t, c do s = s + k; n = n + 1 end
    return s .. " " .. n
  end
  print("rawget", first(rawget, long, 1501), first(next, long, 9), first(iter, long, 1.0))
  local function first (g, t, c)
    local s, n = 0, 0
    for k in g, t, c do s = s + k; n = n + 1 end
    return s .. " " .. n
  end
  print("next", first(next, long), first(iter, long, 0))
end

-- limits
for _, l in ipairs{"1, 1e300", "1, 1e17", "1, math.huge", "-1, -1e300, -1", "1, -1e300", "-1, 1e300, -1",
                   "math.maxinteger - 2, 1e19", "math.mininteger + 2, -1e19, -1", "1, 0/0"} do
  run(l, load("return function (n) local s = 0; for j = 1, n do for i = " .. l ..
              " do s = s + 1; if s % 3 == 0 then break end end end return s end")(), 200)
end

-- constants after a loop whose step is none
run("step", function (n, d)
  local s = 0
  for j = 1, 9 do
    local a, b = 7, j
    for i = 1, n, d do a = 3; b = i end
    s = s + a * 10 + b
  end
  return s
end, 20, 2)

-- item 'p' is read, item 'i' stored; and the same where these could be one place
local function carry (t, p, n)
  local s = 0
  for i = 1, n do local v = t[p - 1]; t[i] = v + 0.5; s = s + v end
  return s
end
local function mixed (t, p, n)
  local s = 0
  for i = 1, n do local v = t[p - 1]; t[i] = v + 1; s = s + v end
  return s
end
local function aliased (t, u, n)
  local s = 0
  for i = 2, n do u[i - 1] = i; local v = t[i - 1]; t[i] = v + 1.5; s = s + v end
  return s
end
for _, p in ipairs{2, 4, 7} do
  run("carry " .. p, function ()
    local t = {1.5, 2.5, 3.5, 4.5, 5.5, 6.5}
    return carry(t, p, 5) .. " " .. table.concat(t, " ")
  end)
  run("mixed " .. p, function ()
    local t = {1, 2.5, 3, 4.5, 5, 6.5}
    return mixed(t, p, 5) .. " " .. table.concat(t, " ")
  end)
end
run("aliased", function ()
  local t, u = {1, 2.5, 3, 4.5, 5, 6.5}, {1, 2, 3.5, 4, 5, 6}
  return aliased(t, u, 5) .. " " .. aliased(t, t, 5) .. " " .. table.concat(t, " ")
end)
