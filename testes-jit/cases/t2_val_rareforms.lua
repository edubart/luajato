-- rare forms of what regions do with calls and metamethods in place

-- a '__tostring' in C, and one that returns nothing on a rare way
local o = setmetatable({}, {__tostring = type})
local function length (n) local s = 0; for i = 1, n do s = s + #tostring(o) end return s end
print(length(200), length(200))
local quiet = setmetatable({}, {__tostring = function (t) if t.none then return end return "text" end})
local function text (n, from)
  local s = 0
  for i = 1, n do quiet.none = i > from; s = s + #tostring(quiet) end
  return s
end
for i = 1, 5 do print(text(200, 200)); print(pcall(text, 200, 100 + i)) end

-- keys of tables whose '__index' and '__newindex' are functions
local data, objs = {}, {}
for i = 1, 16 do objs[i] = {i}; data[objs[i]] = i end
local mt = {__index = function (_, k) return data[k] or -1 end,
            __newindex = function (_, k, v) data[k] = v end}
local function use (n, p, keys, vals)
  local s = 0
  for i = 1, n do
    local k = keys[i % #keys + 1]
    p[k] = vals[i % #vals + 1]
    s = s + #tostring(p[k])
  end
  return s
end
local some = {}  -- (has some of the keys, and gets objects there)
for i = 1, 8 do some[objs[i]] = i end
setmetatable(some, mt)
for i = 1, 4 do print(use(100, some, objs, {1, "two", 3.5, "four"})) end
collectgarbage(); print(rawget(some, objs[3]), rawget(some, objs[12]), data[objs[12]])
local none = {}  -- (had many keys)
for i = 1, 100 do none["k" .. i] = i end
for i = 1, 100 do none["k" .. i] = nil end
setmetatable(none, mt)
local function fresh (n, p)  -- (new objects in an old table)
  for i = 1, n do p[objs[i % 8 + 1]] = i % 3 == 0 and {i} or i end
  return p[objs[(n - 1) % 8 + 1]][1]
end
for i = 1, 4 do collectgarbage(); print(fresh(100, some), fresh(100, none)) end
local function store (n, p) for i = 1, n do p[i * 3] = i end return data[n * 3] end
for i = 1, 4 do print(store(100, none), next(none)) end
local function far (n, p)  -- (with large indices)
  local s = 0
  for i = 1, n do p[i + 0x10000000] = i; s = s + p[i + 0x10000000] end
  return s
end
local big = {}
for i = 1, 100, 2 do big[i + 0x10000000] = 0 end
setmetatable(big, mt)
for i = 1, 4 do print(far(100, big)) end
print(rawget(big, 0x10000005), rawget(big, 0x10000006))
local function made (n, keys)  -- (new ones)
  local s, last = 0, {}
  for i = 1, n do
    local p = setmetatable({}, mt)
    last[1] = p
    p[keys[i % #keys + 1]] = i
    rawset(p, "x", i)
    s = s + p[keys[(i + 1) % #keys + 1]]
  end
  return s, last[1].x
end
local function copied (n, keys, vals)  -- (and copies of a list)
  local s, last = 0, {}
  for i = 1, n do
    local p = setmetatable({table.unpack(vals)}, mt)
    last[1] = p
    p[keys[i % #keys + 1]] = i
    rawset(p, "x", i)
    s = s + p[keys[(i + 1) % #keys + 1]]
  end
  return s, last[1].x
end
for i = 1, 16 do data[objs[i]] = i end
for i = 1, 4 do print(made(100, objs)); print(copied(100, objs, {1, 2, 3})) end

-- 'select' with the number in a string, floor divisions that are integers
local function others (n, x, y)
  local s = 0
  for i = 1, n do s = s + select("2", i, i + 1) + (x // y | 0) + (i % 3 == 0 and x // 2.0 | 0 or 0) end
  return s
end
for i = 1, 4 do print(others(100, 7.5, 2.0)) end
