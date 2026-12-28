-- Two values that a loop carries, of which one is only known to an exit that is not taken any
-- more, have a register each: a sum must not become the index
-- (the only test known to notice t2.val.deadphi)
local function f (a, b)
  local s, c = 0, nil
  for i = 1, 40 do
    if getmetatable(a) then end
    a = {}
    c = {y = i}
    for k = 1, #b do s = s + 100 end
  end
  return s
end
for i = 1, 30 do f({}, {}) end
for i = 1, 6 do print(f({}, {i, 2, 3}), f({}, {})) end
