-- functions that call themselves last with all or some of their extra arguments
local calls = {"f(n - 1, ...)", "f(n - 1, (...))", "f(n - 1, 5, ...)", "f(n - 1, ..., 7)", "f(n - 1, nil, ...)", "f(n - 1)", "f(n - 1, select(2, ...))",
  "f(n - 1, g(...))", "g(f(n - 1, ...))", "f(n - 1, (g(...)))", "o:f(n - 1, ...)", "f(n - 1, #{...})", "(f(n - 1, ...))", "f(n - 1, a, ...)", "h(n - 1, ...)", "h(n - 1, (...))"}
local heads = {"function f (n, ...) local a = 4 E return C end", "function f (n, a, ...) E return C end", "function f (n, ...) local a = ... E return C end",
  "function f (n, a, b, ...) E a = b return C end", "function f (n, ...t) local a = t.n E return C end"}
local ends = {"if n == 0 then return select('#', ...), ... end", "if n <= 0 then return a, ... end"}
local out = {}
for i, c in ipairs(calls) do
  for _, h in ipairs(heads) do
    for _, e in ipairs(ends) do
      local src = "local f, h local function g (a, b) return b, a end local o = {f = function (self, ...) return f(...) end} " ..
        h:gsub("%f[%a][CE]%f[%A]", {C = c, E = e}) .. " " .. h:gsub("f", "h", 1):gsub("^hunction f", "function h"):gsub("%f[%a][CE]%f[%A]", {C = c:gsub("^h", "f"), E = e}) .. " return f"
      local f = assert(load(src))()
      for k = 1, 4 do
        out[#out + 1] = table.concat({pcall(function (...) local a, b, c, d = ... return tostring(a) .. tostring(b) .. tostring(c) .. tostring(d) end, f(20 * k, k, 2, "x"))}, " ", 2)
      end
    end
  end
  print(c, table.concat(out, ";")) out = {}
end
