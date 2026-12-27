-- the slot that a variable had when this was compiled is that of a call later
local f = function (x) local v = 0; return function (a) v = a; return v + x end end
local function p (n, at, g, h)
  local s = 0
  for i = 1, n do
    if i == at then local z = 9.5; debug.upvaluejoin(g, 1, function () return z end, 1); h(); s = s + z end
    s = s + g(i, 2)
  end
  return s
end
for at = 0, 70 do print(p(60, at, f(3), function () end), p(300, at * 4, f(3), collectgarbage)) end
