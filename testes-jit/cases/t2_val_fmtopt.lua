-- A number or nil as an argument of string.format with a conversion that the library
-- itself does ('vresults' in ljit_v_lib.c): the loops are compiled
-- decide: compiled 2, rejected 0
local function list (n)
  local y, s = nil, {}
  for i = 1, n do
    s[#s + 1] = string.format("%q", y)
    if i % 4 == 0 then y = nil else y = i + 0.25 end
  end
  return table.concat(s, " ")
end
for j = 1, 20 do
  local s = list(8 + j)
  if j % 5 == 0 then print(s) end
end
