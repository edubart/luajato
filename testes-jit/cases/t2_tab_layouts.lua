-- Tables of 40 layouts, whose nodes are chained in all ways: a check of a layout that
-- a table has never fails (that would give no wrong result, only slow code).
-- decide: deopts 0;
local code = [[
  local ts, n = ...
  local s = 0
  for i = 1, n do
    local t = ts[i % 4 + 1]
    s = s + t.a@ + t.b@ * t.c@ - t.d@
  end
  return s]]
local make = [[local i = ...; return {a@ = i, b@ = 2, c@ = i + @, d@ = 1}]]
local s = 0
for l = 1, 40 do
  local f, new = load((code:gsub("@", l))), load((make:gsub("@", l)))
  local ts = {new(1), new(2), new(3), new(4)}
  for _ = 1, 3 do
    local ok, x = pcall(f, ts, 100)  -- (pcall: not inlined)
    s = s + x
  end
end
print(s)
