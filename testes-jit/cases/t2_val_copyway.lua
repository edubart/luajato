-- {f(t)}, where 'f' is table.unpack and another function: which one is first, called as in
-- tier 1 or inlined, and with lists of several lengths
local unpack = table.unpack
local lists = {{5, 6, 7}, {1, 6}, {1, 2, 3, 4, 5, 6, 7, 8, 9}, {}}
local function rec(t, n)
  if n and n > 5 then return t[1] end
  return rec(t, (n or 0) + 1)
end
local function first(t) return t[1] end
local function firsttwo(t) return t[1], t[2] end
local others = {rec = rec, first = first, firsttwo = firsttwo}
local function try(name, f, g, from)  -- (from then on the lists change)
  local list = load([[return function(f, t, n)
    local s, u = 0, {f(t)}
    for i = 1, n do s = s + i end
    return u, s
  end]])()
  for r = 1, 4000 do
    local h, t = r > 2000 and r % 3 == 0 and g or f, lists[r > from and r % 4 + 1 or 1]
    local n = h == unpack and #t or h == firsttwo and math.min(#t, 2) or math.min(#t, 1)
    local u, s = list(h, t, 6)
    for i = 1, 10 do
      local want = nil
      if i <= n then want = t[i] end
      if u[i] ~= want then print("wrong", name, r, i, type(u[i])) return end
    end
    if r % 400 < 3 then print(name, r, s, #u, u[1], u[n]) end
  end
end
for _, k in ipairs{"rec", "first", "firsttwo"} do
  try(k .. " after", unpack, others[k], 3000)
  try(k .. " before", others[k], unpack, 1000)
end
