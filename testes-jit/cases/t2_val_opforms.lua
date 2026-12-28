-- every operator between values of all types, constants among them, whose types change
-- after some turns or not, for a sum, a condition, both, or the next turn
local ops = {"+", "-", "*", "/", "//", "%", "^", "&", "|", "~", "<<", ">>", "..", "==", "~=", "<", "<=", ">", ">=", "and", "or"}
local terms = {
  "i", "x", "y", "p", "u[i]", "w[i]", "i / 2", "2", "0", "-1", "3.0", "0.5", "-0.0", "1e300", "'7'", "h", "big", "s1", "o2",
  "(i > 3)", "nil", "o", "-i", "(-x)", "w[1]", "(x + 1)", "f", "63", "0x7fffffffffffffff",
}
local uses = {
  "r = r .. '|' .. show(E)", "local v = E if v then c = c + 1 end r = r .. show(v)", "if E then c = c + 1 else c = c - 2 end",
  "if not (E) then c = c + i end", "f = E", "while E do c = c + 1 break end", "last = E if i == 4 then x, y = y, x end",
  "local v, z = E, i v = v or z c = c + (v == z and 1 or 3)", "u[i] = E c = c + (u[i] and 1 or 0)",
}
local function show (v)
  if v ~= v then return "nan" end
  return type(v) == "table" and "T" or type(v) == "function" and "F" or tostring(v)
end
local mt = {}
for _, e in ipairs{"add", "sub", "mul", "div", "idiv", "mod", "pow", "band", "bor", "bxor", "shl", "shr", "concat", "eq", "lt", "le", "unm"} do
  mt["__" .. e] = function (a, b) return e == "eq" or (type(a) == "number" and a or type(b) == "number" and b or 0) end
end
local mt2 = {__concat = function (a, b) return type(a) == "table" and "A" or "B" end, __add = function () return 77 end,
  __lt = function (a, b) return type(a) == "table" end, __eq = function () return false end}
local env = {show = show, tostring = tostring}
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
for k, op in ipairs(ops) do
  for a, x in ipairs(terms) do
    for b, y in ipairs(terms) do
      local use = uses[(a * 2 + b + k) % #uses + 1]
      local text = use:gsub("%f[%w]E%f[%W]", function () return x .. " " .. op .. " " .. y end)
      local g = load("local u, w, x, y, p, h, big, s1, o, o2 = ... local r, c, f, last = '', 0, 1, 0 for i = 1, 6 do " .. text ..
                     " end return r .. show(f) .. show(last) .. c", "=f", "t", env)
      if g then
        for i = 1, 3 do
          local ok, r = pcall(g, {1, 2, 3, 4, 5, 6}, i < 3 and {1, 2.5, 3, 4, -5, 6} or {1, 2, "3", 4, 5.5, 6}, 1.5, i, i + 0.0,
                              0.25, math.mininteger, "abc", setmetatable({}, mt), setmetatable({}, mt2))
          count = count + 1
          add(ok and r or (r:gsub("%(.*%)", "")))
        end
      end
    end
  end
  print(op, count, sum)
end
