-- Region compiler: '==' of two values of which either or both may be nil, and of a value
-- of any type and a small integer; reads that find nothing, with and without a hash part.
local function board (b, N, r)
  local s = 0
  for y = 1, N do
    for x = 1, N do
      local c = b[(y - 1) * N + x]
      if b[(y - 2) * N + x] == c then s = s + 1 end
      if c == b[y * N + x] then s = s + 2 end
      if b[(y - 2) * N + x] ~= b[y * N + x] then s = s + 4 end  -- (both may be nil)
      if b[-x] == b[N * N + y] then s = s + 8 end
    end
  end
  return s
end
local function fill (N, f) local b = {} for i = 1, N * N do b[i] = f(i) end return b end
local T = setmetatable({}, {__eq = function () return true end})
local U = setmetatable({}, getmetatable(T))
local kinds = {
  function (i) return i * 13 % 3 end, function (i) return i * 13 % 3 / 2 end,
  function (i) return i % 3 == 0 and "a" or "b" end, function (i) return i % 4 == 0 end,
  function (i) return i % 3 == 0 and T or U end, function (i) return i % 2 == 0 and 1 or 1.0 end,
  function (i) return i % 5 ~= 0 and i % 2 or nil end,
}
for k, f in ipairs(kinds) do
  local b, h = fill(5, f), fill(5, f)
  h.x = 1; h[-3] = f(3); h[30] = f(1)  -- (a hash part)
  local s = 0
  for r = 1, 60 do s = s + board(b, 5, r) + board(h, 5, r) end
  b[7] = nil; h[8] = nil
  for r = 1, 60 do s = s + board(b, 5, r) + board(h, 5, r) end
  print(k, s)
end
-- all kinds at the same places, and '__index'
for r = 1, 4 do for k, f in ipairs(kinds) do print(k, board(fill(6, f), 6, r)) end end
local I = setmetatable(fill(5, kinds[1]), {__index = function (_, i) return i % 3 end})
for r = 1, 3 do local s = 0 for i = 1, 60 do s = s + board(I, 5, i) end print(s) end

-- a value of any type and an integer
local values = {3, "3", 3.0, "x", 3.5, -3, false, -3.0, {}, 0, -0.0, 0/0, 127, 127.0, 2^53, math.mininteger, print, 1/0, nil, 128}
local function any (t, n)
  local a, b, c, d, e = 0, 0, 0, 0, 0
  for i = 1, n do
    local v = t[(i * 7) % 20 + 1]
    if v == 3 then a = a + 1 elseif v == "x" then b = b + 1 end
    if v ~= -3 then c = c + 1 end
    if v == 0 then d = d + i end
    if v == 127 or v == 128 then e = e + i end
  end
  return a, b, c, d, e
end
for r = 1, 6 do print(any(values, 200)) end
