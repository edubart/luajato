-- train 55 loop
-- an explicit stack of numbers: push and pop at #t
local function run(n)
  local st, total = {}, 0
  for k = 1, n do
    st[#st + 1] = k & 1023
    local steps = 0
    while #st > 0 do
      local v = st[#st]
      st[#st] = nil
      steps = steps + 1
      if v > 1 then st[#st + 1] = v // 2; if v % 3 == 0 then st[#st + 1] = v // 3 end end
    end
    total = total + steps
  end
  return total
end
print(run(10000))
