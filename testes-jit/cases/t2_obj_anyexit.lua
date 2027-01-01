-- Tables that are not made have a field of any type, and the loop is left at the end of a turn
-- for the collector: each field has its value of the right turn.
local L = {}
for i = 1, 300 do L[i] = i % 4 == 0 and i or i % 4 == 1 and "s" .. i or i % 4 == 2 and i + .5 or i % 8 == 3 end
local bad = 0
local function f1(m, T) local o, r, K = {v = T[1]}, 0, nil
  for i = 2, m do local d = T[i]
    if o.v ~= T[i - 1] then bad = bad + 1 end
    o = {v = d}; K = {i, {i}} ; G = K
  end return r, o.v end
local function f2(m, T) local o, p, q = {v = T[1]}, nil, {}
  for i = 2, m do local d, e = T[i], o.v; p = e
    if e ~= T[i - 1] then bad = bad + 1 end
    o = {v = d, w = e}; q = "k" .. i; G = {q}
  end return p, o.v, o.w end
local function f3(m, T) local o = {v = T[1], w = T[1]}
  for i = 2, m do
    if o.v ~= T[i - 1] then bad = bad + 1 end
    if i > 2 and o.w ~= T[i - 2] then bad = bad + 1 end
    o = {w = o.v, v = T[i]}; G = {i}
  end return o.v, o.w end
local function f4(m, T) local o = {v = T[1]}
  for i, d in ipairs(T) do
    if i > 1 and o.v ~= T[i - 1] then bad = bad + 1 end
    o = {v = d}; G = {i}
  end return o.v end
local function f5(m, T) local o, i, d = {v = T[1]}, 1, nil
  while i < m do i = i + 1
    if o.v ~= T[i - 1] then bad = bad + 1 end
    d = T[i]; o = {v = d}; G = {d}
  end return o.v, d end
local function f6(m, T) local o, i = {v = T[1], k = {v = T[1]}}, 1
  repeat i = i + 1
    if o.k.v ~= T[i - 1] or o.v ~= T[i > 2 and i - 2 or 1] then bad = bad + 1 end
    o = {v = o.k.v, k = {v = T[i]}}; G = {i}
  until i >= m return o.v, o.k.v end
local function f7(m, T) local d, e = T[1], T[1] local function g() return d, e end
  for i = 2, m do
    local a, b = g()
    if a ~= T[i - 1] or b ~= T[i > 2 and i - 2 or 1] then bad = bad + 1 end
    local n = T[i]; e = d; d = n; g = function() return d, e end; G = {i}
  end return g() end
local function wr(...) local t = {...} for i = 1, select("#", ...) do t[i] = tostring(t[i]) end print(table.concat(t, " ")) end
for k, f in ipairs{f1, f2, f3, f4, f5, f6, f7} do
  for _, mode in ipairs{"incremental", "generational"} do collectgarbage(mode)
    for j = 1, 300 do f(300, L) end wr(k, mode, bad, f(300, L))
  end
  collectgarbage("incremental", 100, 1000)
  for j = 1, 200 do f(300, L) end wr(k, bad, f(300, L))
  -- a hook that looks at the objects
  local n = 0
  debug.sethook(function() local s = debug.getinfo(2, "f").func if s ~= f then return end
    local i, o, j, t = 1 while true do local nm, v = debug.getlocal(2, i) if not nm then break end
      if nm == "o" then o = v elseif nm == "i" then j = v end i = i + 1 end
    if o and j and math.type(j) == "integer" and j > 2 then n = n + 1
      local v = o.k and o.k.v or o.v
      if v ~= L[j] and v ~= L[j - 1] then bad = bad + 1 end end end, "", 97)
  for j = 1, 100 do f(300, L) end debug.sethook() wr(k, bad, f(300, L))
end
