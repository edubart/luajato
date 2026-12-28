-- functions without parameters that give all results of a call, where there are none
local function n(...) return select("#", ...) end
local E = {}
local fs = {
 function(q) return (function() q.z = {}; return table.unpack(q) end)() end,
 function(q) return (function() q.z = {}; return table.unpack(q, 2, 1) end)() end,
 function(q) return (function(...) q.z = {}; return ... end)() end,
 function(q) return (function(...) q.z = {}; return select(1, ...) end)() end,
 function(q) return (function(...) q.z = {}; return select(2, ...) end)(1) end,
 function(q) return (function() q.z = {}; return (function() end)() end)() end,
 function(q) return (function() q.z = {}; local function e() end; return e() end)() end,
 function(q) return (function() q.z = {}; return ("abc"):byte(5) end)() end,
 function(q) return (function() q.z = {}; return select(2, 1) end)() end,
 function(q) return (function() q.z = {}; return table.unpack({}) end)() end,
 function(q) return (function() q.z = {}; return ("x"):byte(2, 3) end)() end,
 function(q) return n((function() q.z = {}; return table.unpack(q) end)()) == 0 and 7 or 8 end,
 function(q) return #{(function() q.z = {}; return table.unpack(q) end)()} end,
 function(q) return (function() for i = 1, 2 do q.z = {} end return table.unpack(q) end)() end,
}
for k, f in ipairs(fs) do for i = 1, 3000 do f({}) end; io.write(k, "=", n(f({})), " ") end print()
-- open values that end at the first slot: called from C, so not inlined
local q, z = {}, {}
local function e() z.a = 1; return table.unpack(q) end
local function f() z.a = 1; return e() end
local function g() return table.unpack(q) end
local s = 0
for i = 1, 3000 do s = s + select("#", pcall(e)) + select("#", pcall(f)) + select("#", pcall(g)) end
print(s)
for i = 1, 3000 do
  q[1] = i % 3 == 0 and 1 or nil; q[2] = i % 2 == 0 and 2 or nil
  s = s + select("#", pcall(e)) + select("#", pcall(f)) + select("#", pcall(g))
end
print(s)
