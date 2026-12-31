-- What is new waits longer for its region when there is much code already, and a function
-- longer than a loop ('waits', ljit_r_t2.c).
-- threshold: 100
-- decide: candidates 98, compiled 76, rejected 0;
local s = 0

-- 300 calls (from C: no loop inlines it) are not enough for a function, 1000 are
local function few () s = s + 1; return nil end
local function many () s = s + 2; return nil end
string.gsub(("x"):rep(300), "x", few)
string.gsub(("x"):rep(1000), "x", many)

local function turns (n)
  return load("local n, s = ... for i = 1, n do s = s + i % 7 end return s")(n, s)
end
local body = ("a = (a ~ b) + i; b = b + (a & 0xff); "):rep(60)

-- sixty loops with much code each, the function that they call; more than makes a difference
local f = load("local a, b = 1, 2; return function (i) " .. body .. "return a ~ b end")()
for i = 1, 60 do
  s = s ~ load("local f, s = ... for i = 1, 1000 do s = s ~ f(i) end return s")(f, s)
end
-- now 280 turns are not enough for a loop, 1000 are
for i = 1, 10 do s = turns(280) end
for i = 1, 2 do s = turns(1000) end
-- 280 turns of a loop that has 2000 to go as far as its count tells are, but not without an end
for _, n in ipairs{"2000", "math.huge"} do
  for i = 1, 5 do
    s = load("local s = ... for i = 1, " .. n .. " do s = s + i % 7; if i == 280 then break end end return s")(s)
  end
end

-- a loop that ran far longer than it takes to compile all that: 280 turns are enough again
s = s ~ load("local a, b = ... for i = 1, 1200 do a = b + i " .. ("b = a; a = b; "):rep(600) .. "end return a ~ b")(1, s)
for i = 1, 6 do s = turns(280) end
print(s)
