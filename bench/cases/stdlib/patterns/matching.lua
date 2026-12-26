-- train
local M = {}
local log = ("INFO alice id=73 t=0.38 [job(1)]\nWARN julia id=413 t=1.21 [wait()]\n"):rep(500)
local text = ("a=123 b=467 c=222 "):rep(800)
function M.plain_find()
  local i, s = 1, 0
  repeat
    local j = log:find("id=", i, true)
    if not j then
      break
    end
    s = s + j
    i = j + 3
  until false
  return s
end
function M.captures()
  local s = 0
  for tag, id, dt in log:gmatch("(%u+) %a+ id=(%d+) t=(%d+%.%d+)") do
    s = s + #tag * tonumber(id) + #dt
  end
  return s
end
function M.frontier()
  local s = 0
  for i in log:gmatch("()%f[%u]") do
    s = s + i
  end
  return s
end
function M.balanced()
  local s = 0
  for block in log:gmatch("%b[]") do
    s = s + #block
  end
  return s
end
function M.backreference()
  local s = 0
  for w in ("abc abc def xyz "):rep(1200):gmatch("(%a+)%s+%1") do
    s = s + #w
  end
  return s
end
function M.nongreedy()
  local s = 0
  for name, v in text:gmatch("(%a)=(.-) ") do
    s = s + #name + tonumber(v)
  end
  return s
end
function M.literal_replace()
  local s, n = log:gsub("(%u+) (%a+)", "%2 [%1]")
  return #s + n
end
function M.function_replace()
  local s, n = text:gsub("%d+", function(x)
    return tonumber(x) + 1
  end)
  assert(s:find("a=124", 1, true))
  return #s + n
end
function M.lookup_replace()
  local s, n = log:gsub("%u+", { INFO = "I", WARN = "W" })
  assert(s:find("W julia", 1, true))
  return #s + n
end
function M.escape_url()
  local s = log:gsub("[^%w_.%-]", function(c)
    return ("%%%02X"):format(c:byte())
  end)
  return #s
end
function M.anchored()
  local s = 0
  for row in log:gmatch("[^\n]+") do
    local tag, id = row:match("^(%u+) %a+ id=(%d+)")
    s = s + #tag * tonumber(id)
  end
  return s
end
function M.quoted_strings()
  local s = 0
  for q, v in ([["abc" 'hello' "ok!" ]]):rep(600):gmatch([[(["'])(.-)%1]]) do
    s = s + #v * q:byte()
  end
  return s
end
function M.positions()
  local s = 0
  for a, b in text:gmatch("()%d+()") do
    s = s + (b - a) * a
  end
  return s
end
function M.bounded_backtrack()
  local s = 0
  for i = 1, 1000 do
    if not ("aaaaaaaaaaaa" .. i):match("^a*a*a*b") then
      s = s + i
    end
  end
  return s
end
return M
