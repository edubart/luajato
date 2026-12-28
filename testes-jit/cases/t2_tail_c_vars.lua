-- a C function that is called in the place of a return leaves the frame there: what it
-- calls sees its variables
local function look ()
  for level = 2, 4 do
    local _, p = debug.getlocal(level, 3)
    local n, q = debug.getlocal(level, 4)
    if n == "q" then return p, q end
  end
end
local fs = {
  function (a, b) local p, q = a + 1, b * 0.5 return pcall(look) end,
  function (a, b) local p, q = a, 0.0 for i = 1, b do p = p + 1; q = p * 0.5 end return pcall(look) end,
  function (a, b) local p, q = a .. b, -a return select(2, pcall(look)) end,
  function (a, b) local p, q = a - b, a / b return string.gsub("x", "x", function () P = {look()} end) end,
}
P = {}
for k, f in ipairs(fs) do
  for i = 1, 3000 do f(i, 20) end
  print(k, f(1000, 40))
  print(P[1], P[2])
end
