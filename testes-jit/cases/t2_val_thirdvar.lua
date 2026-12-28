-- Loops over 'pairs' and 'ipairs' with a third variable, where the region begins inside the
-- loop: that is nil in each turn ('vonturn'), whatever the turn before stored there (more of
-- them in t2_val_forforms)
local function loops (t, list)
  local s = 0
  for i = 1, 5 do
    for k, v, x in pairs(t) do s = s + (x or 100); x = 5 end
    for k, v, x, y in next, list do
      if x ~= nil or y then s = s + 1 end
      x, y = k, v
    end
    for k, v, x in ipairs(list) do s = s + (x or 100); x = "a" end
  end
  return s
end
local bad, first = 0
local t, list = {a = 1, b = 2.5, c = "x"}, {4, 5.5, "z"}
for i = 1, 500 do
  local s = loops(t, list)
  if s ~= 3000 then bad = bad + 1; first = first or i .. ": " .. s end
end
print(bad, first)
