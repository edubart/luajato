-- a part of a string that is only compared with a constant is not made
local ends = {1, 2, 3, 0, -1, -2, -3, 5, 40, 41, 42, 100, -40, -41, -100, math.maxinteger, math.mininteger, 1.0}
local strs = {"", "a", "ab", "abc", "--x", "a\0b", ("x"):rep(40), ("x"):rep(41), "ab" .. ("y"):rep(60)}
local consts = {"", "a", "ab", "b", "--", "a\0", "x", ("x"):rep(40), ("x"):rep(41)}
local h, n = 0, 0
for _, k in ipairs(consts) do
  local f = load(([[local strs, ends = ...
    local n, h = 0, 0
    for a = 1, #strs do
      local s = strs[a]
      for b = 1, #ends do
        local i = ends[b]
        if s:sub(i) == %q then n = n + 1 end
        if s:sub(i, i) ~= %q then h = h + a * b end
        for c = 1, #ends do
          local j = ends[c]
          if s:sub(i, j) == %q then n = n + 1; h = (h * 7 + a * b + c) %% 1000003 end
          if %q ~= s:sub(j, i) then h = h + 1 end
        end
      end
    end
    return n, h]]):format(k, k, k, k))
  local a, b = f(strs, ends); f(strs, ends); print(#k, a, b, f(strs, ends))
end
-- the part is still needed, on one way or at an exit
local function part (list, i, j)
  local r, n = nil, 0
  for k = 1, #list do
    local c = list[k]:sub(i, j)
    if c == "ab" then n = n + 1 elseif c == "--" then r = c else n = n + #c end
  end
  return r, n
end
local list = {}
for i = 1, 200 do list[i] = i % 7 == 0 and "--comment" or i % 3 == 0 and "abc" or "text" end
print(part(list, 1, 2)); print(part(list, 1, 2))
list[190] = 12345; list[191] = "--"
print(pcall(part, list, 1, 2))
list[190] = setmetatable({}, {__index = {sub = function () return "--" end}})
print(part(list, 1, 2))
print(pcall(part, list, 1, {}))
local s = 0
for i = 1, 300 do
  local c = string.char(i % 256)
  if c == "a" then s = s + 1 elseif "b" == c then s = s + 10 elseif c == "ab" then s = -1 elseif c ~= "\0" then s = s + 1000 end
end
print(s)
