-- 'pcall' is inlined, also at a call that met another function before
-- decide: inlined: compiled 6,
local function f (x) return x + 1, x end
local function g (f, x) return true, x end
local function run (p, n)
  local s = 0
  for i = 1, n do local ok, v = p(f, i); s = s + v end
  return s
end
for r = 1, 40 do print(run(r % 2 == 0 and pcall or g, 50)) end
