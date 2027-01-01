-- integers and floats in one list, calculated as floats: a result that could be 2^53 + 1, which
-- is no float, is looked at, though the sum of the bounds is 2^53 as a float
local src = [[
  return function (t, r)
    for i = 1, #t do local x = t[i]; r[i] = EXPR end
  end]]
local function show (v)
  return math.type(v) == "float" and ("%a"):format(v) or tostring(v)
end
for _, e in ipairs{"x * 8 - 1", "x * 8 + 1", "x * 8 - 1 - 1", "x * 4 - 4503599627370497",
                   "x * 7 + x - 1", "x * 7 - 1125899906842625", "x * 8", "x * 9",
                   "x + x + x + x + x + x + x + x - 1", "(x - 1) * 8", "x * 4 * 2 - 1"} do
  for _, big in ipairs{1 << 50, (1 << 50) - 1} do
    for _, late in ipairs{big, -big, big + 0.0, -big + 0.0} do
      local f = load((src:gsub("EXPR", e)))()
      local t, r = {}, {}
      for i = 1, 400 do t[i] = (i % 3 == 0) and i + 0.5 or i; r[i] = t[i] end
      for _ = 1, 30 do f(t, r) end
      t[100] = late
      for _ = 1, 3 do f(t, r) end
      print(e, show(late), show(r[99]), show(r[100]), show(r[101]))
    end
  end
end
