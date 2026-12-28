-- string.format by the library itself (not by 'f_format', which has no %q) calls a '__tostring' of
-- strings, numbers, booleans, nil and functions: what that changes is seen by the loop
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

-- a function among values of any type (t1.lib.pcall.fn)
local function any (k, l)
  local s = 0
  for i = 1, k do local x = n; s = s + #string.format("%s|%i", l[i % #l + 1], i) * 100 + n - x end
  return s
end
debug.setmetatable(print, {__tostring = cnt}); n = 0
print(any(300, {"x", 1, 2.5, true}), any(300, {"x", print, 2.5, true}), any(300, {"x", print, 2.5, true}), n)
debug.setmetatable(print, nil)

-- (t1.lib.formats.str) the metatable of strings alone gets a '__tostring', in a loop that ran before without one
do
  local n = 0
  local function f (k, a, b)
    local s, c = 0, nil
    for _ = 1, k do local x = n; c = string.format("%q|%s", a, b); s = s + n - x end
    return s, c
  end
  for _ = 1, 200 do f(3, "a", "b") end
  local mt = getmetatable("")
  mt.__tostring = function () n = n + 1; return "s" end
  local s, c = f(5, "a", "b")
  for _ = 1, 20 do s = s + f(5, "a", "b") end
  mt.__tostring = nil
  print(s, c, n, (f(5, "a", "b")))
end
