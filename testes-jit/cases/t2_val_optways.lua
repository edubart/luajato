-- A value or nil that is tested in many ways: where only what says whether there is a value
-- differs between two ways, both have the same value, and so a join behind that met it on a way
-- that had never made the test's variable, which then got nil or not by chance.
local function f (o, c, d)
  local y = o.v
  if c then
    if d then if not y then return 0 end end
    if y then return 1 end
  else
    if not y then return 2 end
  end
  return y
end
for _, v in ipairs{1, 0.5, "s", {}} do
  local n = {}
  local o, e = {v = v}, {w = v}
  for i = 1, 2000 do
    for _, r in ipairs{f(o, true, true), f(o, true, false), tostring(f(e, true, false)),
                       f(e, true, true), f(e, false), tostring(f(o, false) == v)} do
      n[r] = (n[r] or 0) + 1
    end
  end
  print(type(v), n[0], n[1], n[2], n["nil"], n["true"], n["false"])
end
