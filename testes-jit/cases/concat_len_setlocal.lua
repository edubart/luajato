-- a '__len' that replaces the list of the 'table.concat' that called it, and its separator
local function try (new, sep)
  local o = setmetatable({"a", "b", "c"}, {__len = function ()
    debug.setlocal(2, 1, new)
    if sep then debug.setlocal(2, 2, sep) end
    return 3
  end})
  print(pcall(table.concat, o, ", "))
end
local long = ("x"):rep(2000)
for _ = 1, 3 do
  try(77777777); try(1.5); try(true); try(print)
  try({1, 2, 3}); try({1, 2})
  try({"d", "e", "f"}, " ")
  local ok, s = pcall(table.concat, setmetatable({long, long, long}, {__len = function ()
    debug.setlocal(2, 1, {"d", long, "f"})
    return 3
  end}), "-")
  print(ok, #s, s:sub(1, 3), s:sub(-3))
end
