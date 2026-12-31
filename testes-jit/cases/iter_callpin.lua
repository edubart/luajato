-- A generic loop whose iterator is a table with '__call' is compiled, with both functions in it
-- (iter_callable has the rest).
-- threshold: 200
-- decide: compiled 1, rejected 0
local it = setmetatable({gen = function (last, i) if i < last then return i + 1, i * 2 end end},
                        {__call = function (self, last, i) return self.gen(last, i) end})
local s = 0
for i, x in it, 3000, 0 do s = s + i - x end
print(s)
