-- fields of tables of all kinds, read, written and read again through two names of what may
-- be one table: names, variables as keys, inherited, absent, of other types, just made
local key = {
  "a.x", "a.y", "a.z", "a.m", "a[k]", "a[l]", "a[b]", "a[true]", "a[1.5]", "a[j]", "a.b.x", "a[i & 1 == 0]", "a[ks[j]]",
  "a.a.a.x", "b.x", "a['x' .. j]",
}
local use = {
  "s = s .. show(K)", "local v = K if num(v) then f = f + v end", "K = i", "K = nil", "K = i + 0.5 s = s .. show(b.x)",
  "local v = K K = num(v) and v + 1 or 1 f = f + (num(b.x) and b.x or 0)", "K = b s = s .. show(a.x)",
  "local v = b.x K = 'q' s = s .. show(v) .. show(b.x)", "b.x = i if K then f = f + 1 end",
  "if K == 3 then f = f + i end K = 3", "local v = K b.x = 5 s = s .. show(v) .. show(K)", "K, b.x = b.x, K",
  "if i > 3 then K = i end s = s .. show(K)", "local v = K f = f + (v == nil and 1 or 2) rawset(b, 'x', i)",
  "s = s .. show(rawget(a, 'x')) K = i s = s .. show(rawget(a, 'x'))", "K = i K = i + 1 s = s .. show(K)",
  "local v = K setmetatable(b, i % 2 == 0 and mt or nil) s = s .. show(v) .. show(K)", "K = i a = b",
  "for h, w in pairs(a) do f = f + (num(w) and w or 1) end K = i",
}
local shape = {
  "for i = 1, n do local j = i % 3 + 1 U end", "local i, j = 0, 1 while i < n do i = i + 1 U end",
  "for h = 1, 2 do for i = 1, 3 do local j = h U end end", "for i = 1, n do local j, a, b = 1, b, a U end",
  "for i = 1, n do local j = 2 local a = {x = i, y = b} a.a = a a.b = b U end",
  "local function g (i, a, b) local j = 1 U end for i = 1, n do g(i, a, b) end",
  "for i, a in ipairs(list) do local j = i U end",
}
local mt = {__index = {x = 9, z = 8, m = 7}}
local up = setmetatable({y = "up"}, mt)
local kinds = {
  function () return {x = 1, y = 2, z = 3} end,
  function () return {y = 1.5, x = 2.5} end,
  function () return {} end,
  function () return {x = "s", [1.5] = 3, [true] = 4, [1] = 1, [2] = 2} end,
  function () return setmetatable({y = 1}, mt) end,
  function () return setmetatable({x = 1}, {__index = up}) end,
  function () return setmetatable({z = 0}, {__index = function (t, k) return k == "y" and 5 or nil end}) end,
  function () return setmetatable({}, {__newindex = function (t, k, v) rawset(t, k, v == 3 and 4 or v) end}) end,
  function () return setmetatable({x1 = 1, x2 = false}, {__newindex = up, __index = up}) end,
  function () local t = {} for i = 1, 40 do t["f" .. i] = i end t.x = 3 return t end,
}
local function show (v) return type(v) == "table" and "T" or tostring(v) end
local env = {show = show, num = function (v) return type(v) == "number" end, setmetatable = setmetatable, ipairs = ipairs,
             pairs = pairs, rawset = rawset, rawget = rawget, mt = mt}
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
local function contents (t)
  local keys = {}
  for k, v in next, t do keys[#keys + 1] = show(k) .. "=" .. show(v) end
  table.sort(keys)
  return table.concat(keys, " ")
end
local ks = {"x", "y", "none"}
for a, k in ipairs(key) do
  for b, how in ipairs(use) do
    for c, loop in ipairs(shape) do
      if (a + b + c) % 2 == 0 then
        local text = loop:gsub("%f[%w]U%f[%W]", {U = (how:gsub("%f[%w]K%f[%W]", {K = k}))})
        local f = assert(load("local a, b, n, k, l, ks, list = ... local s, f = '', 0 " .. text .. " return s .. f", "=f", "t", env))
        for d = 0, 2 do
          local t, t2
          local n1 = (a * 7 + b * 3 + c + d // 2) % #kinds + 1
          for i = 1, 3 do
            t, t2 = kinds[n1](), kinds[(n1 + b) % #kinds + 1]()
            t.a, t.b, t2.a, t2.b = t, t2, t2, t
            if (b + d) % 3 == 0 then t2 = t end
            local ok, r = pcall(f, t, t2, 6, "x", "none", ks, {t, t2, t})
            count = count + 1
            add(ok and r or (r:gsub("%(.*%)", "")))
          end
          add(contents(t)); add(contents(t2)); add(contents(up)); up.x = nil
        end
      end
    end
  end
  print(k, count, sum)
end
