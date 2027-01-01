-- decide: rejected 0;
-- loops with hundreds of branches, of integers and of floats, are regions as others are
local function make (k, head, test, body)
  local b = {head}
  for i = 1, k do b[#b + 1] = test:format(i) .. " then " .. body:format(i, i % 7) .. " end" end
  b[#b + 1] = "end return a, s"
  return load(table.concat(b, "\n"))
end
local floats = make(400, "local n = ... local a, s = 0.5, 1.5 for i = 1, n do a = a * 0.7 + i * 0.1",
                    "if a > %d.25", "s = s + 0.25 * %d else s = s - %d.5")
local ints = make(700, "local n = ... local a, s, i = 1, 0, 0 while i < n do i = i + 1 a = (a * 5 + i) % 701",
                  "if a == %d", "s = s + %d a = a + %d")
local mixed = make(300, "local n, t = ... local a, s = 0, 0 for i = 1, n do local x = t[i % #t + 1]",
                   "if x == %d", "s = s + x * %d a = a | %d")
for r = 1, 30 do floats(20); ints(20); mixed(20, {1, 2, 3}) end
print(floats(300))
print(ints(300))
print(mixed(300, {1, 2.0, 3, 299, 300.0, 301}))
print(mixed(300, {7, 8.5, 9}))
print(floats(3000))
