-- '__index' and '__newindex' that are functions, with keys that are known only when it runs:
-- of tables with no keys at all, with others, with some of them, and of several classes
local function run (name, f, ...)
  local r, u
  for i = 1, 60 do r = f(i, ...) end
  u = f(300, ...)
  print(name, r, u, f(20, ...))
end
local words, objs, long = {}, {}, {}
for i = 1, 16 do words[i] = "w" .. i; objs[i] = {i}; long[i] = ("x"):rep(50) .. i end
local data = {}
for i = 1, 16 do data[i] = i; data[words[i]] = i * 2; data[objs[i]] = i * 3; data[long[i]] = i * 4 end

local function sum (n, p, keys)
  local s = 0
  for i = 1, n do s = s + (p[keys[i % #keys + 1]] or 0.5) end
  return s
end
local function proxy (t)
  return setmetatable(t or {}, {__index = function (_, k) return data[k] end,
                                __newindex = function (_, k, v) data[k] = v end})
end
local ints, mixed = {}, {}
for i = 1, 16 do ints[i] = 17 - i end
for i = 1, 16 do mixed[i] = i % 4 == 0 and i or i % 4 == 1 and words[i] or i % 4 == 2 and i + 0.0 or objs[i] end
for name, keys in pairs{ints = ints} do run(name, sum, proxy(), keys) end
run("strings", sum, proxy(), words)
run("objects", sum, proxy(), objs)
run("long", sum, proxy(), long)
run("mixed", sum, proxy(), mixed)
run("others", sum, proxy{x = 1, y = 2}, ints)
run("others s", sum, proxy{x = 1, y = 2}, words)
run("some", sum, proxy{100, 200, 300, 400, w3 = 500}, ints)
run("some s", sum, proxy{100, 200, 300, 400, w3 = 500}, words)
run("some m", sum, proxy{100, 200, [objs[3]] = 300, w5 = "7", [16.5] = 1}, mixed)
run("last", sum, proxy{[16] = 5, w16 = 3, [objs[16]] = 3}, ints)

-- the region was made for a table without the key, and gets one with it
for _, t in ipairs{{}, {x = 1}, {[100] = 1}} do
  local mt = {__index = function (_, k) return k end}
  local p = setmetatable(t, mt)
  local function get (n, p) local s = 0; for i = 1, n do s = s + p[i % 8 + 1] end return s end
  for i = 1, 300 do get(100, p) end
  for _, u in ipairs{{1000, 2000}, {[3] = 1000}, {[3] = 1000, x = 1}, {x = 1, 5}, {5, 6, 7, 8, 9, 10, 11, 12}} do
    io.write(get(10, setmetatable(u, mt)), " ")
  end
  print(get(10, p))
end

-- one table and many keys: something is stored in it later, by all ways
local function later (n, p, set, key)
  local s = 0
  for i = 1, n do
    if i == 250 then set(p, key, 1000) elseif i == 280 then set(p, key, nil) end
    s = s + p[i % 16 + 1]
  end
  return s
end
for _, key in ipairs{1, 5, 16, "a", 17, 2.5} do
  run("later " .. key, later, proxy(), rawset, key)
  run("later x " .. key, later, proxy{x = 1}, rawset, key)
end
run("later fn", function (n, p)
  local s = 0
  for i = 1, n do
    if i == 200 then getmetatable(p).__index = function (_, k) return k * 100 end
    elseif i == 220 then getmetatable(p).__index = data
    elseif i == 240 then setmetatable(p, {__index = function () return 1 end})
    elseif i == 260 then setmetatable(p, nil) end
    s = s + (p[i % 16 + 1] or -1)
  end
  return s
end, proxy())

-- constant keys
local vec = setmetatable({x = 1.5, y = 2.5}, {
  __index = function (t, k) if k == 1 then return t.x elseif k == 2 then return t.y end end,
  __newindex = function (t, k, v) if k == 1 then t.x = v elseif k == 2 then t.y = v else error("no " .. tostring(k), 0) end end})
run("constant", function (n, v)
  for i = 1, n do v[1] = v[2] + i; v[2] = v[1] - i * 0.5 end
  return v[1] + v[2] .. tostring(v[3])
end, vec)
print(pcall(function () for i = 1, 200 do vec[i > 150 and 3 or 1] = i end end), vec.x)
print(pcall(function () for i = 1, 200 do if i > 150 then vec[nil] = i else vec[2] = i end end end), vec.y)

-- a memory of results: absent once
local function memo (how)
  return {__index = function (t, k)
    local v = type(k) == "number" and k * 2 or tostring(#k)
    if how then rawset(t, k, v) else t[k] = v end
    return v
  end}
end
for _, how in ipairs{true, false} do
  local shared, mt = setmetatable({}, memo(how)), memo(how)
  run("memo", function (n) local s = 0; for i = 1, n do s = s + shared[i] + shared[i % 7] end return s end)
  run("memo s", function (n) local s = 0; for i = 1, n do s = s + shared[words[i % 16 + 1]] end return s end)
  run("memo new", function (n)
    local s = 0
    for i = 1, n do
      local m = setmetatable({}, mt)
      for j = 1, 9 do s = s + m[j % 5 + 1] + m[words[j % 5 + 1]] end
      s = s + #m
    end
    return s
  end)
end

-- stores: of a proxy, into the table itself, of nil
local count = 0
local own = {__newindex = function (t, k, v) count = count + 1; rawset(t, k, v) end}
run("store", function (n, p) for i = 1, n do p[i % 16 + 1] = i; p[words[i % 16 + 1]] = i end return data[3] .. " " .. data.w3 end, proxy())
run("store own", function (n)
  local t = setmetatable({}, own)
  for i = 1, n do t[i % 20 + 1] = i; t[words[i % 16 + 1]] = i; if i % 50 == 0 then t[i % 20 + 1] = nil end end
  return #t .. " " .. tostring(rawget(t, "w3")) .. " " .. count
end)
run("store kinds", function (n, keys)
  local t, c = setmetatable({}, own), 0
  for i = 1, n do t[keys[i % 16 + 1]] = i % 3 ~= 0 and i or nil end
  for _ in pairs(t) do c = c + 1 end
  return c .. " " .. count
end, mixed)
run("store new", function (n)
  local c = 0
  for i = 1, n do
    local t = setmetatable({}, own)
    for j = 1, 5 do t[j] = j * i end
    c = c + #t + t[5]
  end
  return c .. " " .. count
end)

-- several classes at one place, and a table without one
local classes = {}
for i = 1, 4 do classes[i] = setmetatable({}, {__index = function (_, k) return k * i end}) end
run("classes", function (n)
  local s = 0
  for i = 1, n do s = s + classes[i % 4 + 1][i] + classes[i // 100 + 1][i] end
  return s
end)
classes[4] = {}; for i = 1, 300 do classes[4][i] = -i end
run("no class", function (n) local s = 0; for i = 1, n do s = s + classes[i % 4 + 1][i] end return s end)

-- calls that yield, fail and call again
local co = coroutine.wrap(function ()
  local p = setmetatable({}, {__index = function (_, k) if k % 50 == 49 then coroutine.yield(k) end return k end,
                              __newindex = function (_, k, v) if k % 50 == 48 then coroutine.yield(-k) end end})
  local s = 0
  for i = 1, 200 do s = s + p[i]; p[i] = s end
  return "end " .. s
end)
for _ = 1, 9 do io.write(tostring(co()), " ") end
print()
local bad = setmetatable({}, {__index = function (_, k) if k > 190 then error("key " .. k, 0) end return k end})
print(pcall(function () local s = 0; for i = 1, 200 do s = s + bad[i] end return s end))
local deep = setmetatable({}, {}); getmetatable(deep).__index = function (t, k) if k <= 0 then return 0 end return t[k - 1] + 1 end
run("deep", function (n) local s = 0; for i = 1, n do s = s + deep[i % 5] end return s + deep[20] end)
run("no result", function (n, p) local c = 0; for i = 1, n do if p[i] == nil then c = c + 1 end end return c end,
    setmetatable({}, {__index = function () end}))
run("nil key", function (n, p, k) local s = 0; for i = 1, n do s = s + p[k] + p[k or i] end return s end,
    setmetatable({}, {__index = function (_, k) return k or 3 end}), nil)
run("float key", function (n, p) local s = 0; for i = 1, n do s = s + p[i / 2] end return s end,
    setmetatable({7, 8, 9}, {__index = function (_, k) return math.type(k) == "float" and k or 1000 end}))
run("far key", function (n, p)
  local s = 0
  for i = 1, n do s = s + p[i << 40] + p[math.maxinteger] + p[math.mininteger]; p[math.maxinteger] = i; p[i - (1 << 60)] = i end
  return s
end, setmetatable({}, {__index = function (_, k) return k & 1023 end, __newindex = function () end}))
