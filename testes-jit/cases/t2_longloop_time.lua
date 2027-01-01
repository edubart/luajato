-- a loop with 1,600 branches that give one variable now an integer, now a float: its region
-- takes only a few times as long to compile as one with a quarter of them
local function run (n)
  local s = {"local a, b = 1, 2.5\nfor r = 1, 4 do for i = 1, 1000 do"}
  for j = 1, n do
    s[#s + 1] = ("if i %% %d == 0 then %s = i end"):format(j % 250 + 3, j % 2 == 0 and "a" or "b")
  end
  s[#s + 1] = "end end return a, b"
  local f = assert(load(table.concat(s, "\n")))
  local t = os.clock()
  print(f())
  return os.clock() - t
end
local short = run(395)
print(run(1580) < 30 * short + 0.5)
