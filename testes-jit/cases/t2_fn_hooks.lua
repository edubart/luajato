-- hooks, and C functions that are tail-called, see closures that were not made (ljit_v_fn.c)
local function K (x) return function (y) return x + y end end
local seen = {}
local function look (tag)
  for l = 2, 5 do
    if not debug.getinfo(l, "l") then break end
    for k = 1, 30 do
      local name, f = debug.getlocal(l, k)
      if not name then break end
      if name:sub(1, 1) ~= "(" and type(f) == "function" and name ~= "look" then
        local u, v = debug.getupvalue(f, 1)
        seen[#seen + 1] = tag .. name .. "." .. tostring(u) .. "=" .. (type(v) == "function" and "fn" or tostring(v))
      elseif name:sub(1,1) ~= "(" and (name == "f" or name == "g") then seen[#seen+1] = tag .. name .. ":" .. type(f)
      end
    end
  end
end
-- a C function that is tail-called sees the variables of the function that calls it
local trace
local function a (n, r)
  local s = 0
  for i = 1, n do s = s + i end
  local v = s
  local f = function (y) v = v + y; return v end
  local g = K(n)
  s = f(1) + g(2)
  if r then return debug.traceback("x", 1) and look("a") end
  return math.abs(s)
end
local function b (n, r)
  local s = 0
  for i = 1, n do
    local w = i
    local f = function (y) w = w + y; return w end
    local g = K(i)
    s = s + f(1) + g(2)
    if r and i == 7 then look("b") end
    s = s + f(1)
  end
  return s
end
for k = 1, 300 do a(k % 9 + 1); b(k % 9 + 1) end
a(5, true); a(9, true); b(9, true); b(8, true)
for c = 1, 60 do
  debug.sethook(function () look("h" .. c) ; debug.sethook() end, "", c)
  a(9); debug.sethook()
  debug.sethook(function () look("i" .. c) ; debug.sethook() end, "", c)
  b(9); debug.sethook()
end
print(#seen); for _, x in ipairs(seen) do print(x) end
