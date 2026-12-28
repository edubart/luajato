-- Constructors with 0 to 3 items of several kinds before an open last one: a call of
-- table.unpack, of other functions, or '...'.  The last item before it may be a new empty
-- table, too, and is not the one that gets the values
local items = {"{}", "e", "nil", "7", "'s'", "one()", "{1}", "{x = 1}"}
local lasts = {"table.unpack(t)", "table.unpack(t, 1, 3)", "table.unpack(t, 2)", "two()", "...",
               "select(2, ...)", "s:byte(1, 2)", "pcall(two)", "table.unpack({})"}
local heads = {""}
for _, a in ipairs(items) do
  heads[#heads + 1] = a .. ", "
  for _, b in ipairs(items) do heads[#heads + 1] = a .. ", " .. b .. ", " end
end
for _, a in ipairs{"{}", "e", "7"} do
  for _, b in ipairs{"{}", "e", "7"} do
    heads[#heads + 1] = a .. ", " .. b .. ", {}, "; heads[#heads + 1] = a .. ", " .. b .. ", e, "
  end
end

local function show (v, deep)
  if type(v) ~= "table" then return tostring(v) end
  local s = {}
  for i = 1, deep and 9 or 4 do s[i] = show(v[i]) end
  return "{" .. table.concat(s, " ") .. " x=" .. tostring(v.x) .. "}"
end

local env = {table = table, select = select, pcall = pcall,
             one = function () return 1, 2 end, two = function () return 5, 6 end}
for _, last in ipairs(lasts) do
  for _, head in ipairs(heads) do
    local f = load(([[local t, n, s = ...
      local function f (t, s, ...) local e = {}; local r = {%s%s}; return r, e end
      local r, e
      for i = 1, n do r, e = f(t, s, "a", "b") end
      return r, e]]):format(head, last), "=f", "t", env)
    local r, e = f({7, 8, 9}, head == "{}, " and 3000 or 60, "xy")
    print(last, head, show(r, true), show(e))
  end
end
