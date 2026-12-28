-- tier 2: a function that calls itself as a tail call and for its arguments: the calls of it
-- that are inlined are no loops
-- decide: compiled 1, rejected 0;
local function ack (m, n)
  if m == 0 then return n + 1 end
  if n == 0 then return ack(m - 1, 1) end
  return ack(m - 1, ack(m, n - 1))
end
print(ack(2, 20), ack(1, 50), ack(3, 3), ack(2, 2.0))
print(pcall(ack, 2))
