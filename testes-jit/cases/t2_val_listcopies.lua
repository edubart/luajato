-- one function, inlined twice in a loop in other slots: the variable that a closure of its loop
-- sets is, in one copy, where the list of the loop is in the other.  The list is no variable
local function make()
  local t = {}
  ;(function() t[1] = 1 end)()
  return t
end

local function last(t)
  local n = 0
  for i, v in ipairs(t) do
    pcall(function() n = n + v end)
  end
  return n
end

local l = make()
for k in ipairs({1, 2, 3}) do
  print(last(l), k, last(l))
  l[#l + 1] = k * 10
end

-- and with other distances of the copies
for k in ipairs({1, 2, 3}) do
  print(last(l), last(l), k, k, last(l))
  l[#l + 1] = k + 0.5
end
