-- functions that call themselves or each other, in all places of an expression, by all
-- kinds of calls, with all kinds of ends
local ends = {
  "if n < 1 then return a end", "if n < 1 then return end", "if n < 1 then return a, n end", "if n < 1 then return 1 elseif n == 2 then a = 2 end",
  "if not (n > 0) then c = c + 1 return c end", "if n <= 0 or a == 3 then return 0 end", "if n < 1 then return b end",
}
local calls = {
  "F(n - 1)", "F(n - 1, a)", "F(n - 1, n)", "F(n - 1, a, b)", "F(n - 2, b, a)", "o:m(n - 1, a)", "o.f(n - 1, 2)", "g(n - 1, a)", "h(n - 1)",
  "(F(n - 1, a))", "select(2, pcall(F, n - 1, a))", "call(F, n - 1, a)", "F(n - 1, F(n - 3))", "x[n - 1]", "F(n - 1, function () return n end)", "F(n - 1, {n})",
}
local uses = {
  "return C", "return num(C) + 1", "return num(a) + num(C)", "local r = C return r", "local r, s = C return s, r", "C return n", "return num(C) + num(C)",
  "a = C return a", "if C then return 5 end return a", "local t = {C} return #t", "return n % 2 == 0 and C or a", "for i = 1, 2 do a = C end return a",
  "if n > 4 then return C end return num(C) - 1", "return C, 1", "c = c + num(C) return c",
}
local names = {"F", "h"}
local function show (...)
  local r = {}
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    r[i] = type(v) == "table" and "T" or type(v) == "function" and "F" or tostring(v)
  end
  return table.concat(r, " ")
end
local env = setmetatable({num = function (v) return type(v) == "number" and v % 1000 or 3 end, show = show}, {__index = _G})
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
for a, call in ipairs(calls) do
  for b, use in ipairs(uses) do
    for c, last in ipairs(ends) do
      if (a + b + c) % 2 == 0 then
        local body = last .. " " .. use:gsub("%f[%w]C%f[%W]", function () return call end)
        local make = load("local c, o, F, g, h, x = 0, {} local function call (f, ...) return f(...) end function F (n, a, b) " .. body ..
          " end function g (n, a) if n < 2 then return a, n end return F(n - 1, a) end function h (n) local a, b = n, 3 " .. body:gsub("F", "h") ..
          " end x = setmetatable({}, {__index = function (_, n) return (F(n)) end}) o.m = function (self, n, a) return F(n, a) end o.f = F" ..
          " return function (n) c = 0 local r = F(n, 1, 2) local s = show(r, F(n, 2)) for i = 1, 3 do s = s .. num((F(n + i, i))) + 1 end return s .. show(h(n)) end", "=f", "t", env)
        local f = make and make()  -- (nil: such a call is no statement)
        for i = 1, make and 6 or 0 do
          local ok, r = pcall(f, i)
          count = count + 1
          add(ok and r or (r:gsub("%(.*%)", "")))
        end
      end
    end
  end
  print(call, count, sum)
end
