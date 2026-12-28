-- the items that 'ipairs' will find are counted before the first turn; that turn makes a call
-- as in tier 1 (the '..' after a failed check), which can change the list, so they are
-- counted again (the check build stops without that)
-- force seed 211
local LONG = ("abcdefghij"):rep(5)
local function f(L)
  local s, s1 = 0, ''
  for w = 1, 3 do
    for i, o in ipairs(L) do
      s1 = s1 .. i; if #s1 > 60 then s1 = '' end
      if s1 == LONG or s1 < 'b' then s = s + #s1 end
      if i > 12 then break end
    end
    s = s - s + s
  end
  return s, i, s1
end
local L = {{}, {}, {}, {}}
for q = 1, 400 do if q % 3 == 0 then L = {} for j = 1, q % 5 do L[j] = {} end end f(L) end print(f(L))
