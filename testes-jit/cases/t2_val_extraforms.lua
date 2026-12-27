-- extra arguments ('...') passed on in all forms by functions with and without parameters
local function list (...) local s = "" for i = 1, select("#", ...) do s = s .. tostring((select(i, ...))) .. " " end return s end
local texts = {
  "return g(select, '#', ...)", "return g(select, 1, ...)", "return rep('#', ...)", "return (rep('#', ...))", "return ty('#', ...)", "local x = ty('#', ...) return x",
  "return g((...))", "return g(((...)))", "return (g(...))", "return g(...)", "return g(..., 1)", "return g(1, ...)", "local a = ... return g(a)",
  "local a, b, c, d = ... return g(a, b, c, d)", "local x = select('#', ...) return x", "return select('#', (...))", "return select('#', ..., 1)",
  "return select('#')", "local s = select return s('#', ...)", "local x = #{...} return x", "local x, y = select(2, ...) return y, x",
  "return select(-1, ...)", "local n = '#' return select(n, ...)", "local a = select(n1, ...) return a", "local a, b = select('#', ...) return a, b",
  "return h(...)", "if ... then return g(...) end return g((...))", "local a, b = g((...)) return b, a", "g(...) return g((...))",
  "return pcall(g, ...)", "return pcall(g, (...))", "return pcall(pcall, g, ...)", "local a, b = pcall(select, '#', ...) return b",
  "return g(nil, (...))", "return o:f((...))", "return o:f(...)", "return g(#..., ...)", "return g({...})", "return g(function () end == ..., ...)",
}
local env = setmetatable({g = count, rep = function (a, b) return a:rep(tonumber(b) or 2) end, ty = type, n1 = 1, h = function (a, b) return b, a end,
  o = {f = function (self, ...) return count(...) end}}, {__index = _G})
local heads = {"local function f (...) T end", "local function f (a, ...) T end", "local function f (a, b, ...) T end", "local function f (...t) T end"}
local loops = {"for i = 1, 8 do s = s .. list(f(C)) end", "local function k (...) return f(C) end for i = 1, 8 do s = s .. list(k(i, i + 1)) end",
  "for i = 1, 8 do local a, b = f(C) s = s .. list(a, b) end", "for i = 1, 8 do f(C) end s = list(f(1))"}
local calls = {"", "i", "i, 2", "i, 'x', nil", "nil", "3, i, 5, nil"}
local n = 0
for a, t in ipairs(texts) do
  local out = {}
  for b, h in ipairs(heads) do
    for c, l in ipairs(loops) do
      for d, x in ipairs(calls) do
        local src = "local list = ... local i, s = 1, '' " .. h:gsub("T", function () return t end) .. " " .. l:gsub("C", function () return x end) .. " return s"
        local f, e = load(src, "=f", "t", env)
        if f then
          n = n + 1
          for i = 1, 4 do
          local ok, r = pcall(f, list)
          if type(r) == "string" then r = r:gsub("0x%x+", ""):gsub("%(.*%)", "") end
          out[#out + 1] = tostring(r):sub(1, 30) end
        end
      end
    end
  end
  print(t, table.concat(out, ";"))
end
print(n)
