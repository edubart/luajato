-- A new object that only a rare way gives away gets no table in the other turns: the region is
-- left there where the ways meet again.  Often: the next version makes the table.
-- threshold: 200
-- decide: compiled 26, rejected 0; entries 1694; deopts 1049
local setmetatable, sqrt = setmetatable, math.sqrt
local kept
local class = {__index = {sum = function (o) return o.x + o.y end}}
local function away (x, y, yes)
  local p = {x = x + y, y = x - y}
  if yes then kept[#kept + 1] = p end
  p.y = p.y + 1  -- (seen in 'kept', too)
  return p.x + p.y
end
local loops = {
  function (n, m) local s = 0 for i = 1, n do s = s + away(i, i % 23, i % m == 0) end return s end,
  function (n, m) local s = 0 for i = 1, n do  -- (the usual way is the one that jumps)
    local p = {x = i, y = 2} if i % m ~= 0 then s = s + 1 else kept[#kept + 1] = p end
    p.x = p.x + 1 s = s + p.x end return s end,
  function (n, m) local s, i = 0, 0 while i < n do i = i + 1
    local p = {i, 5} if i % m == 0 then kept.last = p end s = s + p[1] + p[2] end return s end,
  function (n, m) local s = 0 for i = 1, n do  -- (one in the other)
    local q = {v = i} local p = {q = q, w = 1} if i % m == 0 then kept[#kept + 1] = p end
    q.v = q.v + p.w s = s + p.q.v end return s end,
  function (n, m) local s = 0 for i = 1, n do
    local p = setmetatable({x = i, y = 1}, class) if i % m == 0 then kept[#kept + 1] = p end
    s = s + p:sum() end return s end,
  function (n, m) local s, p = 0, {x = 0} for i = 1, n do  -- (from one turn to the next)
    p = {x = p.x + i} if i % m == 0 then kept[#kept + 1] = p end s = s + p.x end return s end,
  function (n, m) local s = 0 for i = 1, n do for j = 1, 3 do
    local p = {x = i, y = j} if i % m == 0 then kept[#kept + 1] = p if j == 2 then goto next end end
    s = s + p.x * p.y ::next:: end end return s end,
  function (n, m) local s = 0 for i = 1, n do
    local p, r = {x = i}, {x = -i} if i % m == 0 then kept[#kept + 1] = p kept[#kept + 1] = r p = r end
    p.x = p.x + 0.5 s = s + p.x + r.x end return s end,
}
for k = 1, #loops do
  for _, m in ipairs{1000000, 97, 3, 1} do
    local s
    for _ = 1, 8 do kept = {} s = loops[k](400, m) end
    local sum = 0
    for i = 1, #kept do
      local p = kept[i]
      sum = sum + i * ((p.x or p.q.v) + (p.y or 0))
    end
    print(k, m, s, #kept, sum, kept.last and kept.last[1])
  end
end
-- in a long loop: it makes the table, as leaving it costs too much
local code = {"local kept = ... return function (n) local s = 0 for i = 1, n do local p = {x = i} "}
for k = 1, 20 do code[#code + 1] = "s = s + (i ~ " .. k .. ") - (s & " .. k .. ") " end
code[#code + 1] = "if i % 60 == 0 then kept[#kept + 1] = p end s = s + p.x end return s end"
local all = {}
local long = load(table.concat(code))(all)
for _ = 1, 6 do long(500) end
print(long(500), #all, all[#all].x)
