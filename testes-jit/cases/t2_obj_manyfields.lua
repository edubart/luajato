-- A constructor with more than 64 fields, of few names: the table that an exit makes of it, with
-- names that came late and one that is nil by then, has the order of 'pairs' of the interpreter's
local bad = 0
for i = 1, 200 do
  local late = {}
  for k = 1, 6 do late[k] = "o.x" .. i * 6 + k .. " = " .. k end
  local f = load([[return function (n)
    local o
    for k = 1, n do
      o = {]] .. ("a = k, "):rep(70) .. [[}
      ]] .. table.concat(late, "; ") .. [[

      o.a = nil
      if k == n then break end
    end
    return o
  end]])
  local lists = {}
  for j, n in ipairs{1, 1500} do
    local l = {}
    for k in pairs(f()(n)) do l[#l + 1] = k end
    lists[j] = table.concat(l, " ")
  end
  if lists[1] ~= lists[2] then bad = bad + 1 end
end
print(bad)
