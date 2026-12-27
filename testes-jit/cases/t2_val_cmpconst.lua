-- the type of a constant that a comparison's metamethod gets
local seen = {}
local function note(a, b)
  local x = type(a) == "table" and b or a
  local k = (type(a) == "table" and "L" or "R") .. tostring(math.type(x)) .. tostring(x)
  seen[k] = (seen[k] or 0) + 1
  return seen[k] % 3 == 0
end
local M = {__lt = note, __le = note}
local L = {setmetatable({}, M), 3, setmetatable({}, M), 2.5}
local ops = {"o < 1", "o < 1.0", "o <= 2", "o <= 2.0", "o > 3", "o > 3.0", "o >= 4", "o >= 4.0",
             "1 < o", "1.0 < o", "2 <= o", "2.0 >= o", "-7 > o", "-7.0 > o"}
local s = 0
for _, e in ipairs(ops) do
  local f = load("local L, n = ... local c = 0 for i = 1, n do local o = L[i % #L + 1] if " .. e .. " then c = c + 1 end end return c")
  local g = load("local L, n = ... local c = 0 for i = 1, n do local o = L[1] if " .. e .. " then c = c + 1 end end return c")
  for i = 1, 5 do s = s * 3 % 9973 + f(L, 20) + g(L, 20) end
end
print(s)
local ks = {}
for k, v in pairs(seen) do ks[#ks + 1] = k .. " " .. v end
table.sort(ks)
print(table.concat(ks, "\n"))
