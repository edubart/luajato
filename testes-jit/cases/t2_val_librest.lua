-- library calls and lists inside regions, the ways that other cases do not take

local function run (name, f, ...)
  local r
  for i = 1, 60 do r = f(i, ...) end
  print(name, r, f(200, ...))
end

-- lists whose last items are open, where these are not alone
local function some (i) return i, i + 1, i + 2 end
local function pack3 (...) return select("#", ...), ... end
run("after 52", function (n)
  local s = 0
  for i = 1, n do
    local t = {1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,
      27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50, some(i)}
    s = s + t[53] + #t
  end
  return s
end)
run("field nil", function (n, no)
  local s = 0
  for i = 1, n do local t = {x = no, some(i)}; s = s + t[3] + (t.x or 1) end
  return s
end)
run("by the library", function (n, str)
  local s = 0
  for i = 1, n do local t = {string.byte(str, 1, i % 5)}; s = s + #t + (t[2] or 0) end
  return s
end, "abcdef")
run("many", function (n, ...)
  local s = 0
  for i = 1, n do local t = {...}; s = s + #t + t[20] end
  return s
end, table.unpack({1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,
  28,29,30,31,32,33,34,35,36,37,38,39,40}))

-- tonumber
local mixed = {{}, 2, "0x10", false, 3.5, "x", {}}
run("tonumber table", function (n, t)
  local c = 0
  for i = 1, n do local x = t[i % 9 + 1]; if tonumber(x) then c = c + 1 end end
  return c
end, {{}, {}, {}})
run("tonumber any", function (n)
  local s = 0
  for i = 1, n do s = s + (tonumber(mixed[i % 7 + 1]) or 1) end
  return s
end)
for _, base in ipairs{1, 2, 36, 37} do
  run("base " .. base, function (n)
    local ok, r, c = true, 0, 0
    for i = 1, n do
      ok, r = pcall(tonumber, "11", base)
      if ok then c = c + r end
    end
    return tostring(ok) .. c .. tostring(r)
  end)
end
run("base in place", function (n)
  local s = 0
  for i = 1, n do s = s + tonumber("z", 36) + tonumber("101", 2) end
  return s
end)
print(pcall(function () for i = 1, 100 do tonumber("1", i < 90 and 10 or 99) end end))
print(pcall(function () local x; for i = 1, 100 do x = tonumber("1", 37) end end))

-- formats that are none
for _, f in ipairs{"%", "a%5", "%y", "%c|%q"} do
  print(f, pcall(function ()
    local s
    for i = 1, 100 do s = f:format(65, i) end
    return s
  end))
end
print(pcall(function () local s; for i = 1, 100 do s = string.format("%5", i) end end))

-- tostring where strings have no metatable, or one with __tostring
local function str (n) local s = 0; for i = 1, n do s = s + #tostring(i % 2 == 0 and "ab" or "c") end return s end
run("tostring", str)
local mt = getmetatable("")
debug.setmetatable("", nil)
local function none (n) local s = 0; for i = 1, n do s = s + #tostring("ab") end return s end
run("no metatable", none); run("no metatable", str)
debug.setmetatable("", mt)
mt.__tostring = function (s) return s .. "!" end
local function own (n) local s = 0; for i = 1, n do s = s + #tostring("ab") end return s end
run("__tostring", own); run("__tostring", str)
mt.__tostring = nil
run("tostring", own)
debug.setmetatable(true, {__tostring = function (b) return b and "yes" or "no" end})
run("boolean", function (n) local s = ""; for i = 1, n do s = tostring(i % 3 == 0) end return s end)
debug.setmetatable(true, nil)
