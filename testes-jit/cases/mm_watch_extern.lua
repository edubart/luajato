-- A class changes under a hot loop, and the name of the changed method (or
-- "__index") is a string of lua_pushexternalstring, as C libraries make them:
-- it has the long variant even when it is short, and the change must count
-- all the same.  External strings need the test library T (ltests build);
-- without it the names are plain strings.  Run by run.sh
local case = dofile((arg[0]:match(".*/") or "") .. "_harness.lua")

local T = rawget(_G, "T")
local ext = T and T.externstr or function (s) return s end

local function class (f)
  local K = {}
  K.__index = K
  K.get = f
  local objs = {}
  for i = 1, 8 do objs[i] = setmetatable({n = i}, K) end
  return K, objs
end

local function old (o) return o.n end
local function new (o) return o.n + 1000 end

-- a loop of its own for each case, hot before the change
local function try (change)
  local loop = load [[
    local objs, n = ...
    local s = 0
    for i = 1, n do s = s + objs[(i & 7) + 1]:get() end
    return s
  ]]
  local K, objs = class(old)
  local s = 0
  for _ = 1, 100 do s = s + loop(objs, 40) end
  change(K)
  return s .. " " .. loop(objs, 40)
end

case("watch.extern", function ()
  return try(function (K) K[ext"get"] = new end),
         try(function (K) rawset(K, ext"get", new) end),
         try(function (K) K[ext"__index"] = {get = new} end),
         try(function (K) K[ext"get"] = old end)
end)
