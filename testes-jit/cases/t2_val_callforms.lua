-- calls of all kinds: with fewer and more arguments and results than the function has, as a
-- statement, in lists, tail calls, methods, of closures, of what changes from turn to turn
local funcs = {
  "function (a, b) return a end", "function (a, b) return a, b end", "function (a, b) return b, a, a end",
  "function () end", "function (...) return ... end", "function (a, ...) return ..., a end",
  "function (a, ...) return select('#', ...), (...) end", "function (a, b) n = n + 1 return n end",
  "function (a, b) if a then return b end return 1, 2 end", "function (a, b) b = b or a a = nil return b, a end",
  "function (a, b) return id(b, a) end", "function (a, b) return (id(b, a)) end", "function (...) local a, b, c = ... return c, b, a end",
  "function (a, b) local t = {a, b} return t[1], #t end", "function (a, b) return function () return a, b end end",
  "function (a, b) for i = 1, 2 do if i == a then return i end end return b, b end", "function (...) return {...}, n end",
  "function (a, b) local function g () n = n + 1 return a end return g(), g() end", "select", "math.max", "obj", "type",
  "function (a, b) return pcall(id, a, b) end", "function (a, b) n = n + (a == nil and 1 or 2) end",
}
local calls = {
  "F()", "F(i)", "F(i, x)", "F(i, nil)", "F(nil, i)", "F(i, x, i, 4)", "F(id(i, x))", "F(1, id(i, x))", "F((id(i, x)))",
  "F(F(i, i))", "F(i, F(i, 'z'))", "o:f()", "o:f(i)", "o:f(id(i, 1))", "F(...)", "F(i, ...)", "(i % 2 == 0 and F or id)(i, x)", "pcall(F, i, x)",
}
local uses = {
  "C", "local a = C r = r .. show(a)", "local a, b, c = C r = r .. show(a, b, c)", "r = r .. show(C)", "r = r .. show(i, C)",
  "r = r .. show((C))", "local t = {C} r = r .. #t .. show(t[1], t[2])", "if C then n = n + 1 end", "local a a, r = C, r .. show(a)",
  "local function g () return C end r = r .. show(g())", "local a = {n = i, C} r = r .. show(a.n, a[2])", "n = n + select('#', C)",
  "local a <const>, b = C if b then r = r .. show(b) end",
}
local function show (...)
  local r = "("
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    r = r .. (type(v) == "table" and "T" .. #v or type(v) == "function" and "F" or tostring(v)) .. " "
  end
  return r .. ")"
end
local obj = setmetatable({}, {__call = function (_, a, b) return b, a end})
local env = setmetatable({show = show, id = function (...) return ... end, obj = obj}, {__index = _G})
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
for a, fn in ipairs(funcs) do
  for b, call in ipairs(calls) do
    for c, use in ipairs(uses) do
      local text = use:gsub("%f[%w]C%f[%W]", function () return call end)
      if (a + b + c) % 3 == 0 and not (c == 10 and call:find("%.%.%.")) and not (c == 1 and call:find("^%(")) then
        local g = assert(load("local r, n, x = '', 0, 2.5 local F = " .. fn .. " local o = {f = F} for i = 1, 5 do " .. text ..
                              " end return r .. n", "=f", "t", env))
        for i = 1, 3 do
          local ok, r = pcall(g, 7, nil, i > 2 and "s" or 8)
          count = count + 1
          add(ok and r or (r:gsub("%(.*%)", "")))
        end
      end
    end
  end
  print(fn, count, sum)
end
