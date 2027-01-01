-- A variable of any type meets itself after a loop, as it was at the break and as it was typed in
-- the last turn, while the one it came from has gone on to the next turn.
local function f(m, stop, last, t, w)
  local r1, r2
  for j = 1, m do
    local x, s = 0.5, 0.25
    if j == w then x = "first" end
    local q = 0.0
    for i = 1, 5 do
      s = x
      if i == stop then break end
      q = s + 0.5
      if i == last then x = "str" else x = t[i % 4 + 1] end
    end
    r1, r2 = s, x
  end
  return r1, r2
end
local t = {1.5, 2.5, 3.5, 4.5}
for k = 1, 300 do f(10, k % 2 == 0 and 3 or 100, k % 3 == 0 and 5 or 99, t, 99) end
for stop = 0, 7 do
  for last = 5, 6 do print(stop, last, f(10, stop, last, t, 99)) end
end
