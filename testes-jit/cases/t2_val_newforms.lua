-- tables and closures made in each turn: what they hold, how they are used, and where they
-- are still needed: after the loop, in the next turn, in a call, in one way of a branch
local new = {
  "{x = i, y = 2}", "{i, 2.5, 's'}", "{x = i, i}", "{}", "{x = {y = i}}", "{x = old, y = i}", "{f = function () return i end}",
  "setmetatable({x = i}, C)", "setmetatable({}, C)", "make(i)", "make(i, old)", "C.new(i, 1)", "function () return i end",
  "function (d) j = d or j return i, j end", "{...}", "{i, ...}", "{table.unpack(list)}", "{x = i, y = i, x = 3}",
  "{[1] = i, [2] = i}", "{x = nil, y = i}", "{n = 1.5, x = i > 2 and i or 'a'}", "{[j] = i, x = j}",
}
local use = {
  "", "r = r + num(o.x)", "o.x = 5 r = r + num(o.x) + num(o[1])", "old = o", "old = i % 2 == 0 and o or old r = r + num(old.x)",
  "if i == 5 then last = o end", "o.z = i o[1] = o.z r = r + #o + num(o.z)", "keep[i] = o", "o.x, o.y = o.y, o.x r = r + num(o.x)",
  "o.o = o last = o.o", "r = r + size(o)", "if o == old then r = r + 1 end old = o", "local p = o p.x = 7 r = r + num(o.x) o = p",
  "for k, v in pairs(o) do r = r + num(v) end", "o = {x = o, y = o} r = r + num(o.x.x) last = o.y", "o[1] = nil o.x = nil r = r + size(o)",
  "for h = 1, 2 do o.x = num(o.x) + h end r = r + o.x", "table.insert(o, i) r = r + #o", "r = r + num(o:m(2))", "r = r + num(getmetatable(o) == C)",
  "setmetatable(o, C) r = r + num(o:m(1)) last = o", "local g = function () return o end o.x = 3 r = r + num(g().x)", "r = r + num(o(2)) + num(o())",
  "if i > 3 then o.x = i + 1 last = o end r = r + num(o.x)", "o.x = 1 collect(i) r = r + num(o.x) old = o", "if num(o.x) > 3 then break end last = o",
  "r = r + num(o + 1) + num(#o)", "if o == {x = i} then r = r + 1 end", "if {} ~= o then r = r + 1 end last = o", "if o == C.new(i) then r = r + 1 end if C.new(i) == o then r = r + 2 end",
  "if o == last then r = r + 9 end if i == 2 then last = o end", "last = tostring(o):sub(1, 1) r = r + #last",
}
local C = {}
C.__index = C
function C.new (x, y) return setmetatable({x = x, y = y}, C) end
function C:m (n) return n + (tonumber(self.x) or 0) end
C.__add = function (a, b) return C.new((a.x or 1), b) end
C.__call = function (self, n) return n end
C.__eq = function (a, b) return a.x == b.x end
C.__tostring = function (self) return "C" end
local env = setmetatable({C = C, make = function (x, o) local t = {x = x} if o then t.o = o end return t end,
  size = function (t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end,
  num = function (v) return type(v) == "number" and v or v and 1 or 0 end,
  collect = function (i) if i == 3 then collectgarbage("step") end end}, {__index = _G})
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
local function show (v, deep)
  if type(v) ~= "table" then return type(v) == "function" and "F" or tostring(v) end
  if deep > 3 then return "T" end
  local keys = {}
  for k, x in next, v do keys[#keys + 1] = tostring(k) .. "=" .. show(x, deep + 1) end
  table.sort(keys)
  return (getmetatable(v) and "C{" or "{") .. table.concat(keys, " ") .. "}"
end
for a, n in ipairs(new) do
  for b, how in ipairs(use) do
    for c = 1, 2 do
      local text = c == 1 and "for i = 1, 6 do local j = i + 1 local o = " .. n .. " " .. how .. " end"
        or "local i = 0 repeat i = i + 1 local j, o = 'k' o = " .. n .. " " .. how .. " until i >= 6"
      local f = assert(load("local list, keep = {4, 5, 6}, {} local r, old, last = 0, {x = 0} " .. text ..
                            " return r, old, last, keep", "=f", "t", env)) 
      for i = 1, 4 do
        local ok, r, old, last, keep = pcall(f, 7, nil, "v")
        count = count + 1
        if ok then add(show({r, old, last, keep}, 0)) else add((r:gsub("%(.*%)", ""))) end
      end
    end
  end
  print(n, count, sum)
end
