-- evaluation
local M = {}
function M.step_budget()
  local queue = {}
  local s = 0
  for i = 1, 6000 do
    queue[i % 50 + 1] = { x = i, text = "r" .. i }
    if i % 100 == 0 then
      collectgarbage("step", 16)
      s = s + queue[40].x
    end
  end
  return s
end
return M
