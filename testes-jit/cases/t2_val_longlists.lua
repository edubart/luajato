-- Loops over ipairs of more than 4096 items go on behind each part that was checked at once.
local src = [[
local function f(t, lim)
  local s, n = 0, 0
  for i, v in ipairs(t) do s = s + v; n = i end
  return s, n
end
local function g(t, o)
  local n = 0
  for i, v in ipairs(t) do o.n = v; n = n + 1 end
  return n, o.n
end
return f, g]]
for _, e in ipairs{1, 2.5} do
for _, sz in ipairs{1,2,4094,4095,4096,4097,8191,8192,8193,12288,12290} do
    local f, g = load(src)()
    local function mk(n) local t = {} for i = 1, n do t[i] = i%7*e end return t end
    local w = mk(50); for i = 1, 300 do f(w) g(w, {n=0}) end
    print(sz, f(mk(sz))) print(g(mk(sz), {n=0}))
    local t = mk(sz); t[sz] = "9"; print(pcall(f, t)); t[sz-1] = nil ; print(pcall(f, t))
end end
