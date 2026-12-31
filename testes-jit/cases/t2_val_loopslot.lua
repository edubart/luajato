-- decide: compiled 14, rejected 0;
-- The compiler sees a closure whose upvalue is open in the slot that a counted loop elsewhere
-- in the function has for its step: the loop is built again for ever, with all memory
local function f (n)
  local h, v = function () return 7 end, 0
  for c = n, 1, -1 do if c > 19 then v = v + h() end end   -- step in slot 4
  local c = 1
  while c <= n do
    do local x = c; h = function () x = x + 1; return x end; v = v + h() end  -- x in slot 4
    c = c + 1
  end
  return v
end
local s = 0
for r = 1, 3000 do s = s + f(r % 9 + (r % 7 == 0 and 40 or 0)) end
print(s)
