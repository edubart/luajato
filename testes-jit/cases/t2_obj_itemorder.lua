-- the order of keys that come behind the items of a table that is not made, when items get or
-- lose their values after that: an exit has to make it as if each store had been done in turn
local function show (t) local o = {} for k in next, t do o[#o + 1] = k end return table.concat(o, " ") end
function KEEP (t) return t end  -- (a global that was not read yet: the region is left there)
local forms = {
  "t[6] = 6; t[5] = 5; t[1] = nil; t[2] = nil; t[3] = nil; t[4] = nil",
  "t[7] = 6; t[5] = 5; t[4] = nil; t[3] = nil; t[2] = nil; t[1] = nil",
  "t[1] = nil; t[2] = nil; t[3] = nil; t[4] = nil; t[6] = 6; t[5] = 5",
  "t[1] = nil; t[2] = nil; t[3] = nil; t[6] = 6; t[5] = 5; t[1] = i; t[2] = i; t[3] = i",
  "t[6] = 6; if i % 2 == 0 then t[1] = nil; t[2] = nil; t[3] = nil; t[4] = nil end; t[5] = 5",
  "t[6] = 6; t[5] = 5; for j = 1, 1 do t[1] = nil; t[2] = nil; t[3] = nil; t[4] = nil end",
}
for n, form in ipairs(forms) do
  for _, items in ipairs{"i, i, i, i", "nil, nil, nil, i", "i, nil, u[i % 2 + 1], i"} do
    local f = load("local u = {1, 'x'} return function (n) local r for i = 1, n do local t = {" .. items ..
                   "}; " .. form .. "; if i == 9990 then r = KEEP(t) end end return r end")()
    f(1000)
    local t = f(10000)
    local s = show(t)
    t[8] = 1; t[1] = 1  -- (the sizes of its parts are the same, too)
    print(n, items, s, show(t))
  end
end
