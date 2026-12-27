-- items of tables of all kinds, read and written at indices of all forms: the loop's own
-- variable, others that change in each turn or never, constants, outside of the table
local index = {
  "i", "i + 1", "i - 1", "i + j", "j + i", "j - i", "i - j", "k - i", "i - k", "n + 1 - i", "2 * i", "i * 2 - 1",
  "-i + n", "i / 1", "i + 0.0", "i + 0.5", "i % 4", "(i & 3) + 1", "j", "k", "k + j", "i + k + j", "#t - i", "#t",
  "#t + 1", "1", "0", "-1", "2.0", "'x'", "i + top", "i - top", "i + low", "p", "i + p", "q", "u[i]", "i == 3",
  "k + w[i]", "w[i] - i", "i - w[i]", "w[i] - k", "w[i] + i", "k - w[i]", "w[i]", "i + 300000000", "i + 4294967296", "i - 4294967296", "4294967297",
  "i * k", "i // 2", "i << 1", "(i + k) * 2", "i + 1 + j",
}
local use = {
  "s = s .. show(t[X])", "local v = t[X] if num(v) then f = f + v end", "t[X] = i", "t[X] = nil", "t[X] = i + 0.5",
  "local v = t[X] t[X] = num(v) and v + 1 or 1", "local v = t[X] t[X], t[1] = t[1], v", "if t[X] then f = f + 1 end",
  "if t[X] == 3 then f = f + i end", "t[X] = 'y' s = s .. show(t[i])", "t[X] = i f = f + #t",
  "if i > 2 then s = s .. show(t[X]) end", "local x = X t[x] = t", "f = f + (t[X] == nil and 1 or 2) t[X] = 7",
}
local shape = {
  "for i = 1, n do J U end", "for i = n, 1, -1 do J U end", "for i = 1, n, 2 do J U end", "for i = 0, n + 2 do J U end",
  "local i = 1 while i <= n do J U i = i + 1 end", "for h = 1, 3 do for i = 1, n do J U end end",
  "for h = 1, 2 do for i = h, n do local j = h U end end", "for i = -2, 2 do J U end", "for i = 1.0, n do J U end",
}
local kinds = {
  function () return {1, 2, 3, 4, 5, 6} end,
  function () return {1.5, 2.5, 3, 4.5, 5.5, 6.5} end,
  function () return {1, 2.5, "3", 4, true, 6} end,
  function () return {1, 2, nil, 4, 5, nil} end,
  function () return {} end,
  function () return {[0] = 7, [-1] = 8, [3] = 9, [1000] = 1, x = 5} end,
  function () return setmetatable({1, 2, 3}, {__index = function (_, k) return tostring(k) end}) end,
  function () return setmetatable({1, 2, 3}, {__index = {10, 20, 30, 40, 50}}) end,
  function () return setmetatable({1, 2}, {__newindex = function (t, k, v) rawset(t, k, v) end}) end,
  function () return {false, false, 3, 3, "a", "b"} end,
  function () return {1, 2, 3, 4, 5, 6, 7, 8, x = 1, y = 2} end,
}
local function show (v) return type(v) == "table" and "T" or tostring(v) end
local env = {show = show, num = function (v) return type(v) == "number" end, setmetatable = setmetatable}
local far = {1, 1 << 36, 2, -1 << 36, 3, 1 << 30}  -- (outside of any array)
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
local function contents (t)
  local keys = {}
  for k, v in next, t do keys[#keys + 1] = show(k) .. "=" .. show(v) end
  table.sort(keys)
  return table.concat(keys, " ")
end
for a, x in ipairs(index) do
  for b, how in ipairs(use) do
    for c, loop in ipairs(shape) do
      if (a + b + c) % 3 == 0 then
        local text = loop:gsub("%f[%w][JU]%f[%W]", {J = "local j = u[i] or 1", U = (how:gsub("%f[%w]X%f[%W]", {X = x}))})
        local f = assert(load("local t, n, k, u, p, q, top, low, w = ... local s, f = '', 0 " .. text .. " return s .. f", "=f", "t", env))
        for d = 0, 2 do  -- one kind of table, then another
          local t
          local kind = kinds[(a * 5 + b * 3 + c + d // 2) % #kinds + 1]
          for i = 1, 3 do
            t = kind()
            local ok, r = pcall(f, t, 6, 7, {2, 1, 3, 2, 4, 1, 1}, d + 0.0, 2.5, math.maxinteger, math.mininteger, far)
            count = count + 1
            add(ok and r or (r:gsub("%(.*%)", "")))
          end
          add(contents(t))
        end
      end
    end
  end
  print(x, count, sum)
end
