-- methods of objects of one or several classes from lists whose other items, the first one
-- among them, may be no objects, by all kinds of calls
local lists = {
  "A, B", "A, A, A", "false, A, B", "5, B, A, B", "1.5, A, B, A", "7, A, C, E, D, B", "'abc', A, C", "A, 'abc', B", "D, A", "A, D, E", "nil, C, B, A", "E, E, C", "A, B, C, D, E", "{}, A, B", "2.5, D",
  "G, A", "A, G, B", "print, A, B",
}
local calls = {
  "o:m(i)", "o.m(o, i)", "o[k](o, i)", "o:m(i):n(1)", "o:n(2):m(i)", "o:v(i, 2, 3)", "o.x", "o:none(1)", "o(i)", "(o + 1)", "o:m(o:m(1))", "#o", "o:self():m(i)", "o:late(i)",
}
local uses = {
  "if type(o) == 'table' then s = s .. show(C) end", "s = s .. show(C)", "if o then local r, q = pcall(try, o, i, k) s = s .. show(r) .. show(q) end",
  "if type(o) == 'table' and o.x then local q = C if q then n = n + num(q) end end", "if i > 1 then p = o end if type(p) == 'table' then local o = p n = n + num(C) end",
}
local loops = {"for i = 1, #t do local o = t[i] U end", "for i = 2, #t do local o = t[i] U end", "for i, o in ipairs(t) do U end", "for i, o in pairs(t) do U end", "for h = 1, 2 do for i = #t, 1, -1 do local o = t[i] U end end"}
local function class (x, over)
  local c = {x = x}
  c.__index = c
  c.m = function (self, n) return self.x + n end
  c.n = function (self, n) self.x = self.x + n return self end
  c.v = function (self, ...) return select("#", ...) + self.x end
  c.self = function (self) return self end
  c.__call = function (self, n) return self.x * n end
  c.__add = function (a, b) return (type(a) == "table" and a.x or a) + (type(b) == "table" and b.x or b) end
  c.__len = function (self) return self.x end
  for k, f in pairs(over or {}) do c[k] = f end
  return c
end
local A = class(1)
local B = class(2, {m = function (self, n) return n * 2 end})
local C = class(3, {m = function (self, n) if n == 2 then return nil end return self.x end, late = 5})
local D = setmetatable({x = 4, m = function (self) return self.y end}, B) D.__index = D
local E = class(5.5, {n = function (self) return self end, m = function (self, ...) return ..., 1 end})
local G = {m = math.max, n = function (self) return self end, x = 7, self = rawlen}
local function show (v) return type(v) == "table" and "T" or type(v) == "string" and v:gsub("%(.*%)", ""):gsub("0x%x+", "") or tostring(v) end
local env = {show = show, num = function (v) return type(v) == "number" and v or 1 end, type = type, pcall = pcall, ipairs = ipairs, pairs = pairs, print = print}
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
local function make (list)
  local t = {}
  for i = 1, list.n do
    local c = list[i]
    if c == A or c == B or c == C or c == D or c == E then t[i] = setmetatable(i % 2 == 0 and {y = i} or {x = i, y = i}, c) else t[i] = c end
  end
  return t
end
for a, list in ipairs(lists) do
  local items = load("return table.pack(" .. list .. ")", "=l", "t", {A = A, B = B, C = C, D = D, E = E, G = G, print = print, table = table})()
  for b, call in ipairs(calls) do
    for c, use in ipairs(uses) do
      for d, loop in ipairs(loops) do
        local text = loop:gsub("U", function () return (use:gsub("C", function () return call end)) end)
        local f = assert(load("local t, k, p = ... local s, n = '', 0 local function try (o, i, k) return " .. call .. " end " .. text .. " return s .. n", "=f", "t", env))
        for i = 1, 3 do
          local ok, r = pcall(f, make(items), "m")
          count = count + 1
          add(ok and r or show(r))
        end
      end
    end
  end
  print(list, count, sum)
end
