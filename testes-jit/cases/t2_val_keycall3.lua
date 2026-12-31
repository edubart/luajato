-- where '__index' is one of several functions the region leaves the call to tier 1, and does the
-- other way
-- decide: entries 311; deopts 2;
local t = {
  setmetatable({1}, {__index = function (_, k) return k end}),
  setmetatable({2}, {__index = function (_, k) return k * 2 end}),
  setmetatable({3}, {__index = function (_, k) return k * 3 end}),
}
local s = 0
for i = 1, N or 3000 do
  local u = t[i % 3 + 1]
  s = s + u[i % 32 // 30 + 1]
end
print(s)
