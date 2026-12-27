-- string.format by the library itself (not by 'f_format', which has no %q) calls a '__tostring' of
-- strings, numbers, booleans and nil: what that changes is seen by the loop
local n = 0
local function f (k, a, b)
  local s, c = 0, nil
  for _ = 1, k do local x = n; c = string.format("%q|%s", a, b); s = s + n - x end
  return s, c
end
local function g (k, t, b)
  local s, c = 0, nil
  for _ = 1, k do local x = n; c = string.format("%s|%s", t, b); s = s + n - x end
  return s, c:match("|.*")
end
local function cnt (v) n = n + 1; return "<" .. type(v) .. ">" end

local function all (name)
  for _ = 1, 100 do f(2, "a", "b"); f(2, "a", 5); f(2, "a", true); f(2, "a", nil); g(2, {}, "b") end
  print(name, table.concat({f(3, "a", "b")}, " "), table.concat({f(3, "a", 5)}, " "),
        table.concat({f(3, "a", true)}, " "), table.concat({f(3, "a", nil)}, " "),
        table.concat({g(3, {}, "b")}, " "))
end

all("none")
local mt = getmetatable("")
mt.__tostring = cnt; n = 0
local ok, err = pcall(all, "string")
mt.__tostring = nil
print(ok, err, n)
for _, v in ipairs {1, true} do
  debug.setmetatable(v, {__tostring = cnt}); all(type(v)); debug.setmetatable(v, nil)
end
debug.setmetatable(nil, {__tostring = cnt}); all("nil"); debug.setmetatable(nil, nil)
