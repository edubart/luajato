-- The JIT keeps one closure of each function that it saw called, in a table with weak
-- values.  When there is no memory for all of that table, it must not stay without its
-- mode: the functions in it would live for ever.  (Needs the ltests build's 'T')
-- no hooks (without memory the stack has no room for one)
local limit = T and T.alloccount or function () end
local function new(k)  -- a loop that calls a function, both new
  return assert(load("local f, n = ... local s = 0 for i = 1, n do s = s + f(i) end return s + " .. k)),
         assert(load("local up = ... return function (x) return x + up end"))(k)
end
collectgarbage("stop")
for k = 0, 12 do
  local loop, f = new(k)
  limit(k)
  pcall(loop, f, 9000)
  limit()
end
collectgarbage("restart")
local seen, sum = setmetatable({}, {__mode = "k"}), 0
local loop = new(0)
for k = 1, 70 do
  local _, f = new(k)
  seen[f] = true
  sum = sum + loop(f, 3000)
end
collectgarbage() collectgarbage()
print(sum, next(seen))
