-- a floor division by 1 whose result has to be an integer
local list = {}
for i = 1, 100 do list[i] = i end
local function bits (x, n) local r for i = 1, n do r = x // 1 | 0 end return r end
local function item (x, n) local r for i = 1, n do r = list[x // 1.0] end return r end
local function change (x, n, y) local s = 0 for i = 1, n do if i == n then x = y end s = s + (x // 1 | 0) end return s end
for _, x in ipairs{2.5, -2.5, 7, -0.0, 0.99999999999999989, 2^53 - 0.5, 2^53 + 2, -2^63, 99.75, 1e15 + 0.5} do
  print(bits(x, 200), item(x, 200), math.type(bits(x, 200)))
end
for _, x in ipairs{2^63, -2^63 - 2048, 1/0, -1/0, 0/0, "x", {}} do
  print((select(2, pcall(bits, x, 200))))
  print((select(2, pcall(change, 1.5, 200, x))))
end
for _, x in ipairs{1e300, 1/0} do print(item(x, 200)) end
