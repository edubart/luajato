-- a call of an '__index' function that is refused on a way that has ended
local function index (t, k) if k == 5.5 then return "half" end return rawget(t, (tonumber(k) or 0) + 1) end
local function none () end
local inits = {function () return {} end, function () return {1, 2, 3} end, function () return {[0.5] = 1, k1 = 2, [true] = 3} end,
               function () return {10, nil, 30, k3 = 1, [2.5] = 9} end}
for _, fi in ipairs{none, index} do
  for _, fn in ipairs{none, function (t, k, v) if v > 90 then error("no", 0) end rawset(t, k, v + 1) end, false} do
    for _, init in ipairs(inits) do
      local t = setmetatable(init(), {__index = fi, __newindex = fn or nil})
      local s = 0
      local function read (t, k) return t[k] end
      local function write (t, k, v) t[k] = v end
      local function loop (from, to)
        for i = from, to do
          local k = math.maxinteger - i % 3
          if t[k] then s = s + 1 end
          t[k] = i
          if i % 5 == 0 then t[k] = nil elseif i % 7 == 0 then rawset(t, k, nil) end
          write(t, k, i)
          if read(t, k) then s = s + 10 end
          if i % 4 == 0 then t[3] = i end
        end
      end
      for from = 1, 101, 25 do io.write(tostring(pcall(loop, from, from + 24)), " ") end
      print(s, rawget(t, math.maxinteger), rawget(t, 3))
    end
  end
end
