-- the region compares parts of strings
-- decide: rejected 0; entries 1; deopts 0;
local list, n = {"--comment", "text", "file.lua"}, 0
for i = 1, 5000 do
  local s = list[i % 3 + 1]
  if s:sub(1, 2) == "--" then n = n + 1 elseif s:sub(-4) ~= ".lua" then n = n + 2 end
end
print(n)
