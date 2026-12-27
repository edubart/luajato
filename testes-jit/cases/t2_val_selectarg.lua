-- 'select' as an argument, the varargs after it: these calls are not select(n, ...)
local function first(f, n, ...) return f == select and n * 10 + select("#", ...) or -1 end
local function a(...) local r = first(select, 2, ...) return r end
local function b(...) local ok = pcall(select, 2, ...) return ok end
local function c(...) local r = first(1, first(select, 2, ...)) return r end
local function d(...) local x = select(2, ...) return x end
local function e(...) return (first(select, 1, ...)) end
local s, n = 0, 0
for i = 1, 300 do
  s = s + a(i, 5, 7) + c(i, 6) + d(i, 8, 9) + e(3, i)
  if b(i, 7) == true then n = n + 1 end
end
print(s, n)
