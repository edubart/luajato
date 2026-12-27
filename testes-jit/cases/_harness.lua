-- shared harness for the cases: case(name, f) runs f HOT times (so any
-- threshold compiles it) and prints the first and the last (hot) result, and a number
-- made of all (without it if 'dead': dead slots may show older values in some turns,
-- DIFFERENCES.md).
local byte = string.byte  -- (some cases change the metatable of strings)
local HOT = tonumber(os.getenv("JITDIFF_HOT")) or 60
return function (name, f, dead)
  local first, last
  local all = 0
  for it = 1, HOT do
    local r = table.pack(pcall(f, it))
    for i = 1, r.n do r[i] = tostring(r[i]) end
    local s = table.concat(r, " ", 1, r.n)
    if it == 1 then first = s end
    last = s
    for i = 1, #s do all = all * 31 + byte(s, i) end
  end
  print(name, first, (last ~= first) and ("[hot] " .. last) or "", dead and "" or all)
end
