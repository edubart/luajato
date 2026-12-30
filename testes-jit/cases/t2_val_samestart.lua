-- Loops that begin at the same instruction: a 'repeat' at the start of a 'for' that every
-- turn leaves by 'break', at the end of a 'while'; the 'for' has its end behind the region.
-- With and without line numbers
local src = {
  [[local n = ...
    local i, s = 0, 0
    while i < n do
      i = i + 1
      for j = i, i + 3 do
        repeat s = s + j; i = i + 1 until i % 3 == 0
        break
      end
    end
    return i, s]],
  [[local n, t = ...
    local i, s = 0, 0
    while i < n do
      i = i + 1
      for k, v in ipairs(t) do
        repeat s = s + v + k; i = i + 1 until i % 4 == 0
        break
      end
    end
    return i, s]],
  [[local n, t = ...
    local function iter (t, k) k = k + 1; if t[k] then return k, t[k] end end
    local i, s = 0, 0
    while i < n do
      i = i + 1
      for k, v in iter, t, i % 2 do
        while i % 5 ~= 0 do s = s + v * k; i = i + 1 end
        break
      end
    end
    return i, s]],
  [[local n, t = ...
    local i, s = 0, 0
    while i < n do
      i = i + 1
      for j = 1, i do s = s + j; break end
    end
    return i, s]],
  [[local n = ...
    local i, s = 0, 0
    repeat
      repeat
        repeat s = s + i; i = i + 1 until i % 3 == 0
        s = s ~ i
      until i % 7 == 0
      s = s + 1
    until i > n
    return i, s]],
}
for k, code in ipairs(src) do
  for _, strip in ipairs{false, true} do
    local f = load(string.dump(load(code), strip))
    for i = 1, 60 do f(i % 9, {3, 4, 5}) end
    print(k, f(500, {3, 4, 5}))
  end
end
