-- mutate: t2.val.loadguard
-- An item goes to another place and is read there: that place's check does not say that the
-- item may be loaded from where it came, here a key far outside of the array ('vcarry')
local S <const> = 32000
local a = {}
for i = 1, 3 * S do a[i] = 0.5 end
a[1 - S] = 0.25
local function f (a, n, k)
  local s = 0.5
  for i = 1, n, k do
    for j = 1, i * S, S do
      a[j - S], a[j] = a[j], a[j - S]
      a[j] = a[j] * s
    end
  end
  return a[1]
end
local s = 0
for call = 1, 2000 do s = s + f(a, 3, call % 2 + 1) end
print(s, a[1], a[1 + S], a[1 - S])
