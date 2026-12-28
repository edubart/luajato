-- tier 2: '__index' and '__newindex' that are functions, behind some '__index' tables: called
-- with the last of those; fields that come later at each level, other functions and tables,
-- empty tables between, by each kind of instruction, with yields, errors and long chains
local tag = {}
local function chain (n, f, new)
  local levels = {}
  local t = setmetatable({}, {__index = f, __newindex = new})
  tag[t] = "L0"; levels[0] = t
  for i = 1, n do
    t = setmetatable(i % 2 == 0 and {["own" .. i] = i} or {}, {__index = t, __newindex = new and t})
    tag[t] = "L" .. i; levels[i] = t
  end
  return t, levels
end
local function show (t, k) return tag[t] .. k end

local up                                    -- (an upvalue: GETTABUP)
local ways = {
  field = function (t) return t.name end,
  upval = function (t) return up.name end,
  const = function (t) local k <const> = "name"; return t[k] end,
  self = function (t) return t:name() end,
  env = load("local _ENV = ...; return function () return name end"),
}
local names = {"field", "upval", "const", "self", "env"}
local change = {
  function (l) rawset(l[#l], "name", "top") end,
  function (l) rawset(l[#l // 2], "name", "middle") end,
  function (l) rawset(l[0], "name", "first") end,
  function (l) l[1] = nil; getmetatable(l[0]).__index = function (t, k) return tag[t] .. "other" .. k end end,
  function (l) getmetatable(l[0]).__index = {name = "table"} end,
  function (l) getmetatable(l[0]).__index = nil end,
  function (l) setmetatable(l[#l], {__index = function (t) return tag[t] .. "new" end}) end,
  function (l) rawset(l[#l], "another", 1); rawset(l[0], "more", 2) end,
  function (l) setmetatable(l[0], nil) end,
}
for _, name in ipairs(names) do
  for n = 0, 3 do
    for c, ch in ipairs(change) do
      local isself = name == "self"
      local function text (t, k) return isself and function (o) return tag[o] .. show(t, k) end or show(t, k) end
      local t, levels = chain(n, text)
      up = t
      local f = name == "env" and ways.env(t) or ways[name]
      local get = load([[local f, t = ...; return function (n)
        local r = {}; for i = 1, n do local ok, v = pcall(f, t); r[i % 3 + 1] = tostring(ok) .. (ok and tostring(v) or "") end
        return table.concat(r, " ") end]])(f, t)
      local a; for _ = 1, 4 do a = get(40) end
      ch(levels)
      local b; for _ = 1, 3 do b = get(30) end
      if c <= 2 or n == 3 then print(name, n, c, a, (b:gsub("function: %S+", "fn"))) end
    end
  end
end

-- in loops, with both kinds of store, and keys that are missing one after the other
local log = 0
local store = chain(2, function (t, k) return #k end, function (t, k, v) log = log + v; rawset(t, k .. "x", v) end)
local function both (n)
  local s = 0
  for i = 1, n do
    s = s + store.abc + store.de
    store.set = i; store.own2 = i
    s = s + store.setx + (rawget(store, "own2") or 0)
  end
  return s
end
for _ = 1, 30 do both(20) end
print(both(100), log)

-- a class library's way: the function looks into a dictionary and then into the parent
local function class (super)
  local dict = {}
  local c = {super = super, static = {}, dict = dict}
  setmetatable(c.static, {__index = super and function (_, k)
    local r = rawget(dict, k)
    if r == nil then return super.static[k] end
    return r
  end or function (_, k) return rawget(dict, k) end})
  return setmetatable(c, {__index = c.static, __call = function (c, ...) return c:new(...) end})
end
local A = class(); local B = class(A); local C = class(B)
function A.dict:new (x) return setmetatable({class = self, x = x}, {__index = self.dict}) end
A.dict.base = 1; B.dict.own = 2
local function make (n)
  local s = 0
  for i = 1, n do
    local a, b, c = A(i), B:new(i), C(i)
    s = s + a.x + b.x * 2 + c.x * 3 + c.class.base + b.class.own + (a.class.own or 5) + (C.none and 1 or 0)
  end
  return s
end
for _ = 1, 40 do make(20) end
print(make(100))
C.dict.base = 100; print(make(50)); C.static.own = 7; B.dict.base = 3; print(make(50))
A.dict.none = true; print(make(50)); B.dict.new = function (c, x) return A.new(c, -x) end; print(make(50))

-- a function that yields or fails, or whose result is an error where it is used
local y = chain(2, function (t, k) if k == "y" then return coroutine.yield(tag[t]) end error(k, 0) end)
local function gen (n) local s = 0; for i = 1, n do s = s + y.y end return s end
for _ = 1, 20 do
  local co, v = coroutine.wrap(gen), nil
  v = co(30); for i = 1, 30 do assert(i == 30 + 1 or v == "L0"); v = co(i) end
  up = v
end
print(up, pcall(function () for i = 1, 10 do local _ = y.bad end end))
local strict = setmetatable({}, {__index = function (_, k) error("undeclared " .. k, 2) end})
local g = load("return function (n) for i = 1, n do if i == 90 then return x end end end", "=g", "t", strict)()
for _ = 1, 50 do g(80) end
print(pcall(g, 90)); print(pcall(g, 90)); strict.x = 5; print(g(90))

-- longer than what is followed
for _, n in ipairs{15, 16, 17, 18, 40} do
  local t = chain(n, show)
  local r; for _ = 1, 200 do r = t.zzz end
  print(n, r)
end
