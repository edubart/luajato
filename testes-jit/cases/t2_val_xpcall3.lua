-- a region leaves inside of an inlined 'xpcall' for the first time in a coroutine, which yields there
local function handler (m) return "h:" .. tostring(m), 2 end
local list = {}
for i = 1, 200 do list[i] = i end
for _, rest in ipairs{"return b, x, a", "error(x)", "return error('new')", "return"} do
  local loop = load([[
    local list, h = ...
    local function f (a, b) local x = list[a]; if x ~= a then x = coroutine.yield(x) end ]] .. rest .. [[ end
    return function (e)
      local ok, x, y, z
      for i = 1, e do ok, x, y, z = xpcall(f, h, i, 2.5) end
      return ok, x, y, z
    end]], "=f")(list, handler)
  list[190] = 190; loop(150); list[190] = 0.5
  local co = coroutine.wrap(loop)
  print(co(190)); print(co("resumed"))
end

-- the handler is no function any more, in a region of the whole function
local function id (x) return x end
local function call (h) xpcall(id, h, 1) return "ran" end
local function all (t) for k = 1, #t do local ok, e = pcall(call, t[k]) if not ok then return e end end return "all" end
for _ = 1, 1000 do all{print, print} end
print(all{print, 5}, all{print, "h"}, all{id, setmetatable({}, {__call = print})})
