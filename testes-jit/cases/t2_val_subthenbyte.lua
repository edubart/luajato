-- What stands between string.sub and string.byte of its result is done once, also when the byte
-- is not there.
local between = {
 rnd = "r = math.random(1000)", rndf = "r = math.random()", set = "t[1] = t[1] + 1", ins = "table.insert(t, i)", insp = "table.insert(t, 1, i)", rem = "r = table.remove(t)", rset = "rawset(t, 'k', (t.k or 0) + 1)", upv = "u = u + 1", app = "t[#t + 1] = i",
 two = "t[1] = t[1] + 1 local y = s:sub(i, i + 3) r = y:byte(2)", mov = "table.move(t, 1, 1, #t + 1)", fld = "t.n = t.n + i", any = "t[mix[i % 3 + 1]] = (t[mix[i % 3 + 1]] or 0) + 1", smt = "r = setmetatable({t[1]}, t)",
}
local names = {} for k in pairs(between) do names[#names + 1] = k end table.sort(names)
for _, nm in ipairs(names) do
  math.randomseed(42, 7)
  local f = assert(load([[local u, mix = 0, {2, 'a', 3.5} return function(l, t, i0, i1) local r, b = 0, 0
    for i = i0, i1 do local s = l[i % 4 + 1] local x = s:sub(i, i + 3) ]] .. between[nm] .. [[ b = b * 3 % 10007 + (x:byte(2) or 1) end
    return b, type(r) == 'table' and r[1] or r, u end]]))()
  local S = ('abcdefgh'):rep(30) S = {S .. 1, S .. 2, S .. 3, S .. 4}
  for k = 1, 60 do f(S, {1, 2, 3, n = 0}, 1, 200 // 2) end
  local t = {1, 2, 3, n = 0}
  print(nm, f(S, t, 200, 244)) print(f({'', '', 'abcdefghijk', ''}, t, 1, 9)) print(f({'ab', 'abcdef', '', 'a'}, t, -3, 3))
  local o = {} for i = 1, #t do o[i] = tostring(t[i]) end print(table.concat(o, ' '), t.n, t.k, t.a, t[3.5], math.random(100))
end
