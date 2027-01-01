-- decide: compiled 15, rejected 0;
-- The compiler sees a closure whose upvalue is open in the slot in which a loop over 'next'
-- elsewhere in the function has its table: that is no variable, or a check fails in each call
local list = {}
for i = 1, 60 do list[i] = i end
local function f (n)
  local h, v = function () return 7 end, 0
  for c in next, list do if c > 19 then v = v + h() end if c >= n then break end end
  local c = 1
  while c <= n do
    do local x = c; h = function () x = x + 1; return x end; v = v + h() end
    c = c + 1
  end
  return v
end
local s = 0
for r = 1, 3000 do s = s + f(r % 9 + (r % 7 == 0 and 40 or 0)) end
print(s)
