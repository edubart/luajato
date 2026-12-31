-- A variable that keeps, after a counted loop, a value of any type that another one had at the
-- start of the last turn: its spare slot has the one for the next turn by then
local srcs = {[[
  for i = 1, 3 do
    last = x
    if stop[i + j] then n = n + #last break end
    n = n - #last
    x = t[i + j]
    if not x then break end
  end
]], [[
  for i = 3, 1, -1 do
    last = x
    if stop[4 - i + j] then n = n + #last break end
    n = n - #last
    x = t[4 - i + j]
    if not x then x = "nn" break end
  end
]], [[
  for k = 1, 2 do
    for i = 1, 3 do
      last = x
      if stop[i + j + k] then n = n + #last break end
      n = n - #last
      x = t[i + j + k]
      if not x then x = 1 .. "" break end
    end
    r[#r + 1] = last
  end
]]}

for c, src in ipairs(srcs) do
  local f = load([[
    local t, stop, m, r = ...
    for j = 1, m do
      local x, last, n = t[j] or "s", "", 0
  ]] .. src .. [[
      r[#r + 1] = last; r[#r + 1] = n; r[#r + 1] = tostring(x)
    end
    return table.concat(r, " ")
  ]])
  local seen = {}
  for i = 1, 600 do
    local t, stop = {}, {}
    for k = 1, 20 do t[k] = string.char(96 + k); stop[k] = k == 6 + i % 2 end
    t[4] = false
    local r = f(t, stop, 9, {})
    if seen[i % 2] ~= r then seen[i % 2] = r; print(c, i, r) end
  end
end
