-- a chain of '__index' tables as long as Lua allows, or one shorter, that ends in a value that is
-- no table: it counts for the limit like a table, also where its own metatable goes on
local function chain (n, last)
  for _ = 1, n do last = setmetatable({}, {__index = last}) end
  return last
end

local function field (t) return t.x end
local function item (t) return t[1] end
local function method (t) return t:upper() end

for _, n in ipairs{1, 1997, 1998, 1999, 2000, 2001} do
  for _, last in ipairs{5, "text", false, function () return "f" end, rawlen, {}} do
    local t, r = chain(n, last), {}
    for _ = 1, 40 do
      for k, f in ipairs{field, item, method} do
        local ok, e = pcall(f, t)
        r[k] = tostring(ok) .. " " .. tostring(e)
      end
    end
    print(n, type(last), table.concat(r, "; "))
  end
end
