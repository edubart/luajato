-- closures that are not made (ljit_v_fn.c): variables that functions inside them have,
-- too, new tables as variables, closures of a turn after their loop, many slots

local function run (name, f)
  local s = 0
  for i = 1, 40 do s = s + f(i) end
  print(name, s, f(300))
end

-- a function inside of the closure changes the variable, only reads it, or has another
local function changes (n)
  return function () local function h () n = n + 1; return n end return h() + h() end
end
local function reads (n, m)
  return function () local function h (x) return x + n end return h(m) + h(1) end
end
local function other (n)
  return function (x) local function h () x = x + 1; return x end return h() + n end
end
run("changes", function (n) local s = 0; for i = 1, n do s = s + changes(i)() end return s end)
run("reads", function (n) local s = 0; for i = 1, n do s = s + reads(i, 2)() end return s end)
run("other", function (n) local s = 0; for i = 1, n do s = s + other(i)(3) end return s end)

-- two closures of one function have the variable; another one has another variable
local function two (n, m)
  local function set (x) n = x end
  local function not_n () return m end
  set(n + not_n())
  return function () return n end
end
run("two", function (n) local s = 0; for i = 1, n do s = s + two(i, 5)() end return s end)

-- the variable is a new table
local function object (n)
  local t = {x = n, y = 1}
  return function (k) t.y = t.y + k; return t.x + t.y end
end
run("object", function (n) local s = 0; for i = 1, n do s = s + object(i)(2) end return s end)

-- a closure of the last turn is called after its loop
run("last", function (n)
  local s = 0
  for i = 1, n do
    local g, h
    for j = 1, 3 do g = function () return i * j end; h = function () return i end end
    s = s + g() + h()
  end
  return s
end)

-- an exit while it is there, with a table and a closure as its variables
local function pair (n)
  local t = {x = n}
  local function get (k) return t.x + k end
  return function (k) return get(k) + n end
end
local seen
run("exit", function (n)
  local s = 0
  for i = 1, n do
    local g = pair(i)
    if i % 97 == 50 then seen = g; s = s + #tostring(i) end
    s = s + g(1)
  end
  return s
end)
print(seen(5), seen(6))

-- a variable beyond the 128 slots of a set
local src = {"local id = ...\nreturn function (n) local s = 0; for i = 1, n do\n"}
for k = 1, 140 do src[#src + 1] = "local v" .. k .. " = i + " .. k end
src[#src + 1] = "local function g (x) v140 = v140 + x; return v140 + v1 end"
src[#src + 1] = "s = s + g(2) + g(1) end return s end"
run("many", load(table.concat(src, "\n"))())
