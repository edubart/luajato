-- a function whose own region is compiled when it begins, as the slots of its loops hold what
-- earlier calls, or other functions, left there: metatables, iterators and functions that it
-- makes itself, of a new kind in later calls
local function callable (kind)
  local f = setmetatable({a = kind}, {__call = function (t, x) return t.a * x + 1 end})
  local s = 0
  for i = 1, 9 do s = s + f(i) end
  return s
end

local function proxy (kind)
  local p = setmetatable({at = {x = kind, y = 3}}, {
    __index = kind == "2" and {x = 5, y = 6} or function (t, k) return t.at[k] end,
    __newindex = function (t, k, v) t.at[k] = v end})
  for i = 1, 7 do p.x = p.x + p.y + i end
  return p.x
end

local list = {5, 6, 7, 8, 9}
local function iterate (kind)
  local n = 0
  local function next1 (t, i) if i < #t then return i + 1, t[i + 1] end end
  local function next2 () n = n + 1; if n <= #list then return n, list[n] end end
  local s = 0
  for i, v in kind == 1 and next1 or next2, list, 0 do s = s + i * v end
  return s
end

local function fields (kind)
  local o = setmetatable({}, {__index = kind == 1 and {x = 2} or {x = "3", y = 1}})
  local s = 0
  for i = 1, 5 do s = s + o.x * i; if o.y then s = s + o.y end end
  return s
end

local function litter (a, b, c, d, e, f, g, h)
  local t = {a, b, c, d, e, f, g, h}
  return #t, a, b, c, d, e, f, g, h
end

local function drive (n, f, a, b)
  local last
  for i = 1, n do
    if i % 7 == 0 then litter({}, f, "x", 1.5, 2, print, list, f) end
    last = f(i > n - n // 3 and b or a)
  end
  return last
end

for _, n in ipairs{50, 700, 4000} do
  print(n, drive(n, callable, 17, 1.5), drive(n, proxy, 2, "2"),
        drive(n, iterate, 1, 2), drive(n, fields, 1, 2))
end
local co = coroutine.wrap(function () return drive(3000, callable, 3, 4) end)
print(co(), pcall(drive, 3000, callable, 2, {}))
