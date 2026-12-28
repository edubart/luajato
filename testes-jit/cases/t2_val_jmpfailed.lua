-- the end of a branch where a check has failed for good (a number of either kind is
-- joined with a float, and 'big' lies beyond 2^53).  It is no reason to refuse the jump:
-- outside of loops that would leave the function without tier 2.
-- threshold: 20
-- decide: compiled 10,
local function f (a, n, big)
  local x = big
  if a then
    for i = 1, n do x = i * 0.5 end
  else
    x = 2
  end
  return x
end
local i, s = 0, 0
local function call ()  -- (called from C, so that 'f' is not inlined)
  i = i + 1
  local r = f(i % 5 ~= 0, i % 2, i % 4 == 0 and (1 << 53) + i or i)
  s = s ~ (math.type(r) == "integer" and r or 7)
end
string.gsub(string.rep("x", 20000), "x", call)
print(s)
