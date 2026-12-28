-- table.unpack with ends that regions refuse or that are far away; s:sub(i, j):byte(k) at
-- the ends of a string and of the integers
-- (the only test known to notice t2.val.unwanted)
local unpack = table.unpack
local max, min = math.maxinteger, math.mininteger
local function show(...) local t = {...}; for i = 1, select("#", ...) do t[i] = tostring(t[i]) end
  return select("#", ...) .. ":" .. table.concat(t, ",") end
local function run(name, args, body, ...)  -- (a function of its own each)
  local f = load("local unpack, show = ...; return function(" .. args .. ") local r = 0; for n = 1, 40 do " .. body .. " end return r end")(unpack, show)
  for i = 1, select("#", ...) do
    local a = select(i, ...)
    for _ = 1, 3 do print(name, pcall(f, unpack(a, 1, 4))) end
  end
end
local t = {1, 2.5, "x", true, 5, 6, 7, 8, 9, 10, 11}
run("back", "t", "r = show(unpack(t, 5, 1))", {t}, {{}})
run("zero", "t", "local a, b = unpack(t, 0); r = show(a, b)", {t}, {{[0] = 0, 1, 2}})
run("nine", "t", "local a, b = unpack(t, 9); r = show(a, b)", {t}, {{1}})
run("many", "t", "r = show(unpack(t))", {t}, {{1, 2, 3, 4, 5, 6, 7, 8}}, {{1}}, {{}})
run("some", "t", "r = show(unpack(t, 2, 9))", {t}, {{1}})
run("two", "t, i, j", "local a, b, c = unpack(t, i, j); r = show(a, b, c)",
    {t, 1, 3}, {t, 2, 1}, {t, 3, 2.0}, {t, "2", 3}, {t, 2.5, 3}, {t, max, max}, {t, min, min}, {t, min, max})
run("next", "t, i", "local a, b = unpack(t, i, i + 1); r = show(a, b)", {t, 1}, {t, 10}, {t, 11}, {t, -1}, {t, max}, {t, min})
run("none", "t, i", "r = show(unpack(t, i, i - 1))", {t, 1}, {t, max}, {t, min})
run("all", "t", "r = show(unpack(t, 0x8000000000000000, 0x7fffffffffffffff))", {t})
local s = "abcdefgh"
run("byte", "s, i", "r = show(s:sub(i, i + 2):byte(2))", {s, 1}, {s, 7}, {s, 8}, {s, 9}, {s, 0}, {s, -3}, {s, max}, {s, max - 1}, {s, min}, {"", 1}, {s, "2"}, {s, 2.0})
run("byte to the end", "s, i", "r = show(s:sub(i):byte(3))", {s, 1}, {s, 6}, {s, 7}, {s, -3}, {s, max}, {s, min}, {12345, 1})
run("byte beyond", "s, i", "r = show(s:sub(i, i + 1):byte(3))", {s, 1}, {s, max})
run("byte of two", "s, i, j", "r = show(s:sub(i, j):byte(1))", {s, 2, 4}, {s, 4, 2}, {s, -2, -1}, {s, 1, max})
run("and a store", "s, i, t", "local p = s:sub(i, i + 1); t.p = p; r = p:byte(2)", {s, 1, {}}, {s, 8, {}}, {s, 8, {p = 1}})
run("later", "s, i, t", "local p = s:sub(i, i + 1); local b = p:byte(2); r = b .. p", {s, 1}, {s, 7}, {s, 8})
-- '__index' is called for the items that nobody wants, too
local called = 0
local holes = setmetatable({1, nil, 3}, {__index = function (_, k) called = called + 1; return k end})
run("index", "t", "local a = unpack(t, 1, 3); r = r + a", {holes}, {t})
run("index of all", "t", "local a, b = unpack(t); r = r + b", {holes}, {t})
print(called)
run("index fails", "t", "local a = unpack(t, 1, 2); r = a",
    {t}, {setmetatable({1}, {__index = function () error("called", 0) end})})
