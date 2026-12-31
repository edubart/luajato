-- regions do these calls of '__index' and '__newindex' themselves, whatever the key
-- decide: rejected 0; entries 23; deopts 10;
local data, words = {}, {"a", "b", "c"}
for i = 0, 9 do data[i] = i end
for i = 1, 3 do data[words[i]] = i end
local p = setmetatable({}, {__index = function (_, k) return data[k] end,
                            __newindex = function (_, k, v) data[k] = v end})
local v = setmetatable({x = 1}, {__index = function (t, k) return t.x + k end})
local s = 0
for i = 1, 5000 do
  p[i % 10] = i % 7
  s = s + p[i % 10] + p[words[i % 3 + 1]] + v[1] + v[i]
end
print(s)
