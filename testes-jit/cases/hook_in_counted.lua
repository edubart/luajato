-- a hook set by something that a counted loop runs is seen at once, not after more turns
local on, n, first
local function set () debug.sethook(function (e, l) n = n + 1; first = first or l end, "l") end
local function trip (i) if i == on then set() end return i end
local mt = {__index = function (_, k) return trip(k) end, __concat = function (a, b) trip(b) return "x" end,
  __tostring = function (s) trip(s.v) return "o" end, __len = function (s) return trip(s.v) end,
  __eq = function (a, b) trip(a.v) return true end, __lt = function (a, b) trip(a.v) return true end,
  __add = function (a, b) return trip(b) end, __newindex = function (_, k, v) trip(k) end,
  __call = function (_, k) return trip(k) end, __close = function (s) trip(s.v) end}
local o, q = setmetatable({v = 0}, mt), setmetatable({v = 0}, mt)
local two = {1, 2}
local co = coroutine.wrap(function (x) while true do x = coroutine.yield(trip(x)) end end)
local fs = {
  gsub = function (m) local s = 0 for i = 1, m do s = s + #string.gsub("a", "a", function () trip(i) end) end return s end,
  sort = function (m) local s = 0 for i = 1, m do table.sort(two, function (a, b) trip(i) return a < b end) s = s + 1 end return s end,
  index = function (m) local s = 0 for i = 1, m do s = s + o[i + 0.0 == i and i or 1] end return s end,
  concat = function (m) local s = 0 for i = 1, m do s = s + #(o .. i) end return s end,
  tostr = function (m) local s = 0 for i = 1, m do o.v = i s = s + #tostring(o) end return s end,
  len = function (m) local s = 0 for i = 1, m do o.v = i s = s + #o end return s end,
  eq = function (m) local s = 0 for i = 1, m do o.v = i if o == q then s = s + 1 end end return s end,
  lt = function (m) local s = 0 for i = 1, m do o.v = i if o < q then s = s + 1 end end return s end,
  add = function (m) local s = 0 for i = 1, m do s = s + (o + i) end return s end,
  newindex = function (m) local s = 0 for i = 1, m do o[i] = i s = s + 1 end return s end,
  call = function (m) local s = 0 for i = 1, m do s = s + o(i) end return s end,
  plain = function (m) local s = 0 for i = 1, m do s = s + trip(i) end return s end,
  pcall = function (m) local s = 0 for i = 1, m do local _, x = pcall(trip, i) s = s + x end return s end,
  xpcall = function (m) local s = 0 for i = 1, m do local _, x = xpcall(trip, print, i) s = s + x end return s end,
  wrap = function (m) local s = 0 for i = 1, m do s = s + co(i) end return s end,
  close = function (m) local s = 0 for i = 1, m do do o.v = i local c <close> = o s = s + 1 end s = s + 1 end return s end,
  direct = function (m) local s = 0 for i = 1, m do if i == on then debug.sethook(function (e, l) n = n + 1; first = first or l end, "l") end s = s + 1 end return s end,
  load = function (m) local s = 0 for i = 1, m do local d; local f = load(function () trip(i) if d then return nil end d = 1 return "return 1" end) s = s + f() end return s end,
}
local names = {} for k in pairs(fs) do names[#names + 1] = k end table.sort(names)
for _, k in ipairs(names) do
  local f = fs[k]
  on = 0 for _ = 1, 30 do f(100) end
  on, n, first = 57, 0, nil
  local r = f(100) debug.sethook()
  io.write(k, " ", tostring(r), " ", n, " ", tostring(first), "\n")
end
-- a finalizer sets it
local function gcs (m) local s = 0 for i = 1, m do local t = {i} s = s + #t end return s end
for _ = 1, 20 do gcs(200) end
n, first = 0, nil
setmetatable({}, {__gc = function () set() end})
collectgarbage() gcs(10) debug.sethook() print("gc", n > 9)
